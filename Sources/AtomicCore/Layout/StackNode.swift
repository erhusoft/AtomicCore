import Foundation
/// The size a container was given, and the proposal it came from.
private struct PlacedSize: Equatable {
    var size: LayoutSize
    var proposal: ProposedLayoutSize
}

/// A row or a column of a grid: it is as long as the longest of its cells.
private struct GridTrack {
    let cells: [LayoutEngineBox]
    let priority: Double
    /// How long a cell is when it is offered a length, and a breadth or none.
    let measure: (LayoutEngineBox, _ length: CGFloat?, _ breadth: CGFloat?) -> Double

    private func length(_ offered: CGFloat?) -> Double { cells.reduce(0) { max($0, measure($1, offered, nil)) } }

    /// How much the cell that can grow the most grows. Among those without an end, one with a longer minimum grows less.
    private var flexibility: (Double, Double) {
        cells.reduce((0, 0)) { most, cell in
            let least = measure(cell, 0, nil), top = measure(cell, .infinity, nil)
            return max(most, top.isFinite ? (top - least, 0) : (.infinity, -least), by: <)
        }
    }

    private func max(_ a: (Double, Double), _ b: (Double, Double), by less: ((Double, Double), (Double, Double)) -> Bool) -> (Double, Double) {
        less(a, b) ? b : a
    }

    private func max(_ a: Double, _ b: Double) -> Double { Swift.max(a, b) }

    /// Shares `room` out: first among the tracks of the highest priority, and among those first to the ones that can
    /// grow the least. The ones that can grow the same are all offered the same.
    static func share(_ room: CGFloat?, among tracks: [GridTrack]) -> [Double] {
        guard let room, room.isFinite, tracks.count > 1 else { return tracks.map { $0.length(room) } }
        let flexibility = tracks.map(\.flexibility)
        var left = Double(room), found = tracks.map { _ in 0.0 }
        for priority in Set(tracks.map(\.priority)).sorted(by: >) {
            var waiting = tracks.indices.filter { tracks[$0].priority == priority }
            while let least = waiting.map({ flexibility[$0] }).min(by: <) {
                let offered = Swift.max(0, left / Double(waiting.count))
                let now = waiting.filter { flexibility[$0] == least }
                for index in now {
                    found[index] = tracks[index].length(offered)
                    left -= found[index]
                }
                waiting.removeAll { flexibility[$0] == least }
            }
        }
        return found
    }
}

/// The views of a line and what there is between them. It is worked out when it is needed: what is only a part of the
/// content of a container is never placed on its own.
private final class LineViews {
    private let children: [LayoutEngineBox]
    private let horizontal: Bool
    private let spacing: CGFloat?

    init(_ children: [LayoutEngineBox], horizontal: Bool, spacing: CGFloat?) {
        self.children = children
        self.horizontal = horizontal
        self.spacing = spacing
    }

    lazy var present = children.filter(StackNode.isPresent)
    lazy var absent = present.count < children.count ? children.filter { child in !present.contains { $0 === child } } : []
    /// The gap after each view but the last.
    lazy var gaps = zip(present, present.dropFirst()).map { view, next in
        spacing.map { Double($0) } ?? view.spacing.distance(to: next.spacing, horizontal: horizontal)
    }
    lazy var allGaps = gaps.reduce(0, +)
    lazy var average = gaps.isEmpty ? 0 : allGaps / Double(gaps.count)
    lazy var prioritized = present.map { PrioritizedChild(engine: $0, priority: $0.priority) }
}

/// The node of a container: measures its children and gives each one a region.
enum StackNode {
    /// - Parameters:
    ///   - children: The nodes of the parts, in order.
    ///   - arrangement: Where each part goes, or `nil` for several views where one goes: they are stacked.
    ///   - container: Tells the container from any other, when the node may be a part of its content.
    static func engine(children: [LayoutEngineBox], arrangement: StackArrangement?, container: Int = 0) -> LayoutEngineBox {
        let views = ContainerParts.views(of: children, in: container)
        let node = node(views, arrangement)
        switch arrangement {
        case nil, .row, .column, .gridRow, .grid, .layers, .fitting:
            var isLine = true
            switch arrangement {
            case .grid, .layers, .fitting: isLine = false
            default: break
            }
            node.parts = ContainerParts(container: container, views: views, isLine: isLine) {
                engine(children: $0, arrangement: arrangement, container: container)
            }
        default: break
        }
        return node
    }

    private static func node(_ children: [LayoutEngineBox], _ arrangement: StackArrangement?) -> LayoutEngineBox {
        // Read what comes from the graph now, so that measuring and drawing only use values.
        switch arrangement {
        case nil:
            return line(children, horizontal: false, spacing: nil, guide: HorizontalAlignment.center.guide)
        case .row(let spacing, let alignment, let mirrored):
            return line(mirrored() ? children.reversed() : children, horizontal: true, spacing: spacing(),
                        guide: alignment().guide)
        case .column(let spacing, let alignment):
            return line(children, horizontal: false, spacing: spacing(), guide: alignment().guide)
        case .gridRow(let spacing, let alignment):
            let row = line(children, horizontal: true, spacing: spacing(), guide: (alignment() ?? .center).guide)
            row.gridCells = children.flatMap { $0.gridCells ?? [$0] }
            row.gridRowAlignment = alignment()
            return row
        case .grid(let spacing, let columnSpacing, let alignment):
            let rows = children.flatMap { $0.gridRows ?? [$0] }.filter(isPresent)
            let node = grid(rows, rowSpacing: spacing(), columnSpacing: columnSpacing(), alignment: alignment())
            node.gridRows = rows
            return node
        case .layers(let alignment):
            return layers(children, alignment: alignment())
        case .fitting(let axes, _):
            return fitting(children, axes: axes())
        case .custom(let adapter):
            return adapter.engine(children: children)
        case .made(let make):
            return make(children)
        case .cells:
            let node = line(children, horizontal: false, spacing: 0, guide: HorizontalAlignment.leading.guide)
            node.lazyCells = children.flatMap { $0.lazyCells ?? [$0] }
            return node
        }
    }

    /// The items of each child, the children ordered by their `zIndex`. Children with the same one keep their order.
    static func inDrawingOrder(_ parts: [(LayoutEngineBox, [DisplayListItem])]) -> [DisplayListItem] {
        guard parts.contains(where: { $0.0.drawingOrder != 0 }) else { return parts.flatMap(\.1) }
        return parts.enumerated().sorted { a, b in
            let (left, right) = (a.element.0.drawingOrder, b.element.0.drawingOrder)
            return left != right ? left < right : a.offset < b.offset
        }.flatMap(\.element.1)
    }

    /// Whether a child draws or takes room; one that does neither, like an optional view that is not there, gets no
    /// spacing. A child that takes nothing until it is offered room, like a spacer with no minimum length, is there.
    static func isPresent(_ child: LayoutEngineBox) -> Bool {
        if child.lazyRows?.isMade == false { return true }
        let size = child.size(ProposedLayoutSize.unspecified)
        if size.width > 0 || size.height > 0 { return true }
        let offered = child.size(ProposedLayoutSize(width: .infinity, height: .infinity))
        if offered.width > 0 || offered.height > 0 { return true }
        // Last, because drawing tells the views inside about a place that is not the one they will have.
        return child.items(in: LayoutRect(size: size)).contains { $0.isDrawing }
    }

    private static func line(
        _ children: [LayoutEngineBox],
        horizontal: Bool,
        spacing: CGFloat?,
        guide: GuideKey
    ) -> LayoutEngineBox {
        let line = LineViews(children, horizontal: horizontal, spacing: spacing)

        func main(_ size: LayoutSize) -> Double { horizontal ? size.width : size.height }
        func cross(_ size: LayoutSize) -> Double { horizontal ? size.height : size.width }

        /// The size of each child for a proposal of the whole line.
        func sizes(_ proposal: ProposedLayoutSize) -> [LayoutSize] {
            let resolved = PrioritizedStack.resolve(children: line.prioritized, spacing: line.average, proposal: proposal,
                                                    axis: horizontal ? .horizontal : .vertical)
            return zip(resolved.widths, resolved.heights).map { length, breadth in
                horizontal
                    ? LayoutSize(width: length, height: breadth)
                    : LayoutSize(width: breadth, height: length)
            }
        }

        /// How far across the line each child is moved so that their alignment guides meet, and the line's breadth.
        func insets(_ sizes: [LayoutSize]) -> (insets: [Double], across: Double) {
            // Where the guides of something endless meet cannot be told.
            if sizes.contains(where: { !cross($0).isFinite }) { return (sizes.map { _ in 0 }, .infinity) }
            let guides = zip(line.present, sizes).map { $0.dimensions($1)[guide] }
            let meeting = guides.max() ?? 0
            let insets = guides.map { meeting - $0 }
            let across = zip(insets, sizes).reduce(0) { max($0, $1.0 + cross($1.1)) }
            return (insets, across)
        }

        func total(_ sizes: [LayoutSize]) -> LayoutSize {
            let along = zip(line.present, sizes).reduce(line.allGaps) { $0 + main($1.1) }
            let across = insets(sizes).across
            return horizontal
                ? LayoutSize(width: along, height: across)
                : LayoutSize(width: across, height: along)
        }

        /// The size of each child, and how far across it is moved, in a line of `size` that was offered `proposal`.
        /// Without a breadth on offer, several children are offered the one of the line, so that they can be as broad.
        let placed = LastValue<PlacedSize, (sizes: [LayoutSize], insets: [Double])>()
        func arrange(_ size: LayoutSize, _ proposal: ProposedLayoutSize) -> (sizes: [LayoutSize], insets: [Double]) {
            placed.value(for: PlacedSize(size: size, proposal: proposal)) {
                var proposal = proposal
                if line.present.count > 1 {
                    if horizontal {
                        proposal.height = proposal.height ?? size.height
                    } else {
                        proposal.width = proposal.width ?? size.width
                    }
                }
                let sizes = sizes(proposal)
                return (sizes, insets(sizes).insets)
            }
        }
        let node = LayoutEngineBox(measure: { total(sizes($0)) }, place: { frame, proposal in
            let (sizes, crossInsets) = arrange(frame.size, proposal)
            var offset = 0.0
            var parts: [(LayoutEngineBox, [DisplayListItem])] = []
            let drawing = LazyDrawing.current
            let breadth = horizontal ? proposal.height ?? frame.height : proposal.width ?? frame.width
            var hidden: [(node: LayoutEngineBox, frame: LayoutRect)] = []
            for (index, ((child, size), inset)) in zip(zip(line.present, sizes), crossInsets).enumerated() {
                let spacing = index < line.gaps.count ? line.gaps[index] : line.average
                let region = horizontal
                    ? LayoutRect(x: frame.origin.x + offset, y: frame.origin.y + inset,
                                 width: size.width, height: size.height)
                    : LayoutRect(x: frame.origin.x + inset, y: frame.origin.y + offset,
                                 width: size.width, height: size.height)
                offset += main(size) + spacing
                if let span = child.lazyRows {
                    drawing.scroll?.place(span, in: region, breadth: breadth, vertical: !horizontal, spacing: spacing,
                                          drawing: drawing)
                    if !span.isMade {
                        parts.append((child, child.items(in: region)))
                        continue
                    }
                }
                if drawing.isInLazyStack, !child.isLine {
                    if drawing.hides(region) {
                        hidden.append((child, region))
                    } else {
                        var inside = drawing
                        inside.isInLazyStack = false
                        parts.append((child, inside.draw { child.items(in: region) }))
                    }
                } else {
                    parts.append((child, child.items(in: region)))
                }
            }
            // What takes no room may still want to hear of its life.
            let notes = line.absent.flatMap { $0.items(in: LayoutRect(origin: frame.origin, size: .zero)).filter(\.isLifecycleMarker) }
            return inDrawingOrder(parts) + notes + drawing.standing(for: hidden, at: frame.origin)
        })
        node.mergedGuides = { [weak node] key, size in
            let (sizes, crossInsets) = arrange(size, node?.proposal(for: size) ?? ProposedLayoutSize(size))
            var offset = 0.0
            var rects: [LayoutRect] = []
            for (index, ((child, size), inset)) in zip(zip(line.present, sizes), crossInsets).enumerated() {
                rects.append(horizontal ? LayoutRect(x: offset, y: inset, width: size.width, height: size.height)
                                        : LayoutRect(x: inset, y: offset, width: size.width, height: size.height))
                offset += main(size) + (index < line.gaps.count ? line.gaps[index] : line.average)
            }
            return LayoutEngineBox.merged(key, of: line.present, in: rects)
        }
        node.spacingSource = .made { .line(line.present, horizontal: horizontal) }
        // The line's guide across it is where its children's guides meet; only register it as an explicit guide when
        // it is a non-geometric guide (baseline/custom) or a child actually sets an explicit guide for it.
        if !guide.isStandardGeometric || children.contains(where: { $0.alignmentGuides[guide] != nil }) {
            node.alignmentGuides[guide] = { [weak node] dimensions in
                let size = LayoutSize(width: dimensions.width, height: dimensions.height)
                let (sizes, crossInsets) = arrange(size, node?.proposal(for: size) ?? ProposedLayoutSize(size))
                for ((child, size), inset) in zip(zip(line.present, sizes), crossInsets)
                where cross(size) > 0 || child.alignmentGuides[guide] != nil {
                    return inset + child.dimensions(size)[guide]
                }
                return 0
            }
        }
        return node
    }

    /// Rows one above the other. The cells of every row share the column widths; a child that is not a row spans the
    /// whole grid.
    private static func grid(
        _ rows: [LayoutEngineBox],
        rowSpacing given: CGFloat?,
        columnSpacing: Double,
        alignment: Alignment
    ) -> LayoutEngineBox {
        /// The column each cell of a row starts at; a cell takes as many columns as it asks for.
        func starts(_ cells: [LayoutEngineBox]) -> [Int] {
            var column = 0
            return cells.map { cell in
                defer { column += cell.gridColumnSpan }
                return column
            }
        }
        let rowStarts = rows.map { $0.gridCells.map(starts) }
        let count = zip(rows, rowStarts).reduce(0) { result, pair in
            guard let cells = pair.0.gridCells, let last = cells.last, let start = pair.1?.last else { return result }
            return max(result, start + last.gridColumnSpan)
        }
        // The gap after each row but the last: what the cells of its columns want, or the whole rows.
        let gaps = zip(rows, rows.dropFirst()).map { row, next -> Double in
            if let given { return given }
            guard let cells = row.gridCells, let others = next.gridCells, !cells.isEmpty, !others.isEmpty else {
                return (row.gridCells ?? [row]).flatMap { cell in
                    (next.gridCells ?? [next]).map { cell.spacing.bottom.distance(to: $0.spacing.top) }
                }.max() ?? 0
            }
            return zip(cells, others).reduce(0) { max($0, $1.0.spacing.bottom.distance(to: $1.1.spacing.top)) }
        }
        // A column behaves as one child that is as large as its largest cell. A cell over several columns does not
        // widen them.
        var columnAlignments: [HorizontalAlignment?] = []
        let columns = (0..<count).map { column in
            let inColumn = zip(rows, rowStarts).flatMap { row, starts -> [LayoutEngineBox] in
                guard let cells = row.gridCells, let starts else { return [] }
                return zip(cells, starts).compactMap { cell, start in start == column ? cell : nil }
            }
            columnAlignments.append(inColumn.lazy.compactMap { $0.layoutValues[GridColumnAlignmentKey.self] }.first)
            let cells = inColumn.filter {
                $0.gridColumnSpan == 1 && !$0.layoutValues[GridCellUnsizedAxesKey.self].contains(.horizontal)
            }
            return GridTrack(cells: cells, priority: cells.map(\.priority).max() ?? 0) {
                cell, width, height in cell.size(ProposedLayoutSize(width: width, height: height)).width
            }
        }

        /// The width of `count` columns from `start`, with the spacing between them.
        func spanWidth(_ widths: [Double], from start: Int, count: Int) -> Double {
            let end = min(widths.count, start + count)
            guard start < end else { return 0 }
            return widths[start..<end].reduce(0, +) + columnSpacing * Double(end - start - 1)
        }
        /// Where column `index` starts, from the grid's left edge.
        func columnOffset(_ widths: [Double], _ index: Int) -> Double {
            widths.prefix(index).reduce(0) { $0 + $1 + columnSpacing }
        }

        struct Solution {
            var columns: [Double]
            var heights: [Double]
            var size: LayoutSize
        }
        func solve(_ proposal: ProposedLayoutSize) -> Solution {
            let widths = GridTrack.share(proposal.width.map { $0 - columnSpacing * Double(max(0, columns.count - 1)) }, among: columns)
            let cellsWidth = widths.reduce(0, +) + columnSpacing * Double(max(0, widths.count - 1))
            var width = cellsWidth
            let tracks = zip(rows, rowStarts).map { row, starts -> GridTrack in
                guard let cells = row.gridCells, let starts else {
                    let unsized = row.layoutValues[GridCellUnsizedAxesKey.self]
                    let offered = unsized.contains(.horizontal) ? cellsWidth : proposal.width
                    if !unsized.contains(.horizontal) {
                        width = max(width, row.size(ProposedLayoutSize(width: offered, height: proposal.height)).width)
                    }
                    return GridTrack(cells: [row], priority: row.priority) { row, height, _ in
                        row.size(ProposedLayoutSize(width: offered, height: height)).height
                    }
                }
                let sized = zip(cells, starts).filter { !$0.0.layoutValues[GridCellUnsizedAxesKey.self].contains(.vertical) }
                let spans = Dictionary(sized.map {
                    (ObjectIdentifier($0.0), spanWidth(widths, from: $0.1, count: $0.0.gridColumnSpan))
                }, uniquingKeysWith: { first, _ in first })
                return GridTrack(cells: sized.map(\.0), priority: max(row.priority, sized.map(\.0.priority).max() ?? 0)) { cell, height, _ in
                    cell.size(ProposedLayoutSize(width: spans[ObjectIdentifier(cell)] ?? 0, height: height)).height
                }
            }
            let heights = GridTrack.share(proposal.height.map { $0 - gaps.reduce(0, +) }, among: tracks)
            let height = heights.reduce(0, +) + gaps.reduce(0, +)
            return Solution(columns: widths, heights: heights, size: LayoutSize(width: width, height: height))
        }

        /// The cells, and the rows that are not made of cells, with where they go.
        func place(in frame: LayoutRect, _ proposal: ProposedLayoutSize) -> [(node: LayoutEngineBox, rect: LayoutRect)] {
            let solution = solve(proposal)
            var parts: [(node: LayoutEngineBox, rect: LayoutRect)] = []
            var y = frame.origin.y
            for (index, ((row, starts), height)) in zip(zip(rows, rowStarts), solution.heights).enumerated() {
                if let cells = row.gridCells, let starts {
                    let vertical = (row.gridRowAlignment ?? alignment.vertical).factor
                    for (cell, start) in zip(cells, starts) where start < solution.columns.count {
                        let column = spanWidth(solution.columns, from: start, count: cell.gridColumnSpan)
                        let size = cell.size(ProposedLayoutSize(width: column, height: height))
                        let anchor = cell.layoutValues[GridCellAnchorKey.self]
                        let horizontal = (columnAlignments[start] ?? alignment.horizontal).factor
                        parts.append((cell, LayoutRect(
                            x: frame.origin.x + columnOffset(solution.columns, start)
                                + max(0, column - size.width) * (anchor.map { Double($0.x) } ?? horizontal),
                            y: y + max(0, height - size.height) * (anchor.map { Double($0.y) } ?? vertical),
                            width: size.width,
                            height: size.height)))
                    }
                } else {
                    let size = row.size(ProposedLayoutSize(width: frame.width, height: height))
                    parts.append((row, LayoutRect(
                        x: frame.origin.x + max(0, frame.width - size.width) * alignment.horizontal.factor,
                        y: y, width: size.width, height: size.height)))
                }
                y += height + (index < gaps.count ? gaps[index] : 0)
            }
            return parts
        }

        let node = LayoutEngineBox(measure: { solve($0).size }, place: { frame, proposal in
            inDrawingOrder(place(in: frame, proposal).map { ($0.node, $0.node.items(in: $0.rect)) })
        })
        node.spacingSource = .made { .line(rows, horizontal: false) }
        node.mergedGuides = { [weak node] key, size in
            let parts = place(in: LayoutRect(size: size), node?.proposal(for: size) ?? ProposedLayoutSize(size))
            return LayoutEngineBox.merged(key, of: parts.map(\.node), in: parts.map(\.rect))
        }
        return node
    }

    private static func layers(_ children: [LayoutEngineBox], alignment: Alignment) -> LayoutEngineBox {
        let (hGuide, vGuide) = (alignment.horizontal.guide, alignment.vertical.guide)

        // Only the children of the highest priority make the stack larger. The others are offered its size.
        let highest = children.map(\.priority).max() ?? 0
        let counts = children.map { $0.priority == highest }
        let leading = zip(children, counts).filter(\.1).map(\.0)

        /// Where each child goes so that the guides of all of them meet, and the size of what they cover together.
        func arrange(_ children: [LayoutEngineBox], _ counts: [Bool], _ sizes: [LayoutSize]) -> (origins: [LayoutPoint], extent: LayoutSize) {
            let dimensions = zip(children, sizes).map { $0.dimensions($1) }
            func axis(_ length: (LayoutSize) -> Double, _ guide: GuideKey) -> (line: Double, extent: Double) {
                let own = zip(zip(dimensions, sizes), counts).filter(\.1).map(\.0)
                if own.contains(where: { !length($0.1).isFinite }) { return (0, .infinity) }
                let line = own.map { $0.0[guide] }.max() ?? 0
                let extent = own.map { line - $0.0[guide] + length($0.1) }.max() ?? 0
                return (line, max(extent, own.map { length($0.1) }.max() ?? 0))
            }
            let x = axis({ $0.width }, hGuide), y = axis({ $0.height }, vGuide)
            let origins = dimensions.map { dims in
                LayoutPoint(x: x.line - dims[hGuide], y: y.line - dims[vGuide])
            }
            return (origins, LayoutSize(width: x.extent, height: y.extent))
        }

        let placed = LastValue<PlacedSize, (sizes: [LayoutSize], origins: [LayoutPoint])>()
        /// Several children are proposed the size of the stack, so that shapes grow to the largest of them.
        func arranged(_ size: LayoutSize, _ given: ProposedLayoutSize) -> (sizes: [LayoutSize], origins: [LayoutPoint]) {
            let proposal = children.count == 1 ? given : ProposedLayoutSize(size)
            return placed.value(for: PlacedSize(size: size, proposal: proposal)) {
                let sizes = children.map { $0.size(proposal) }
                return (sizes, arrange(children, counts, sizes).origins)
            }
        }
        let node = LayoutEngineBox(measure: { proposal in
            arrange(leading, leading.map { _ in true }, leading.map { $0.size(proposal) }).extent
        }, place: { frame, proposal in
            let (sizes, origins) = arranged(frame.size, proposal)
            return inDrawingOrder(zip(zip(children, sizes), origins).map { pair, origin in
                let (child, size) = pair
                return (child, child.items(in: LayoutRect(x: frame.origin.x + origin.x, y: frame.origin.y + origin.y,
                                                          width: size.width, height: size.height)))
            })
        })
        node.spacingSource = .made { .layers(children) }
        node.mergedGuides = { [weak node] key, size in
            let (sizes, origins) = arranged(size, node?.proposal(for: size) ?? ProposedLayoutSize(size))
            return LayoutEngineBox.merged(key, of: children, in: zip(origins, sizes).map {
                LayoutRect(x: $0.x, y: $0.y, width: $1.width, height: $1.height)
            })
        }
        return node
    }

    /// Shows one child: the first whose ideal size fits what is proposed along `axes`, or the last one.
    private static func fitting(_ children: [LayoutEngineBox], axes: Axis.Set) -> LayoutEngineBox {
        guard let last = children.last else { return LayoutEngineBox(measure: { _ in .zero }, draw: { _ in [] }) }

        func choice(_ proposal: ProposedLayoutSize) -> LayoutEngineBox {
            children.dropLast().first { child in
                let ideal = child.size(ProposedLayoutSize.unspecified)
                return !(axes.contains(.horizontal) && ideal.width > proposal.width ?? .infinity)
                    && !(axes.contains(.vertical) && ideal.height > proposal.height ?? .infinity)
            } ?? last
        }

        let node = LayoutEngineBox(measure: { choice($0).size($0) }, place: { frame, proposal in
            let child = choice(proposal)
            return child.items(in: LayoutRect(origin: frame.origin, size: child.size(proposal)))
        })
        node.spacingSource = .node(children[0], keeping: .all)
        func shown(_ node: LayoutEngineBox?, _ size: LayoutSize) -> ViewDimensions {
            choice(node?.proposal(for: size) ?? ProposedLayoutSize(size)).dimensions(size)
        }
        node.mergedGuides = { [weak node] key, size in shown(node, size).explicitValue(key) }
        for guide in Set(children.flatMap(\.alignmentGuides.keys)) {
            node.alignmentGuides[guide] = { [weak node] dimensions in
                let size = LayoutSize(width: dimensions.width, height: dimensions.height)
                return shown(node, size)[guide]
            }
        }
        return node
    }

}
