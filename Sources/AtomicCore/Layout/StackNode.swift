import AtomicGraph
import Foundation
/// The size a container was given, and the proposal it came from.
private struct PlacedSize: Equatable {
    var size: LayoutSize
    var proposal: ProposedLayoutSize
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

    lazy var present = children.filter { !$0.isNothing }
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
    ///   - modified: Tells it even when it takes the node whole, for the modifiers around it.
    static func engine(
        children: [LayoutEngineBox], arrangement: StackArrangement?, container: Int = 0, modified: Int = 0
    ) -> LayoutEngineBox {
        let views = ContainerParts.views(of: children, in: container)
        // What is only a part of the content of a container, or no container at all, is nothing without views.
        if container != 0 || arrangement == nil, views.allSatisfy(\.isNothing) {
            return .nothing(noting: views.flatMap(\.notes))
        }
        let node = node(views, arrangement)
        // The views that are not there are not placed. The parts of a grid are not either: it takes their rows.
        let isGrid = switch arrangement {
        case .grid, .gridRow: true
        default: false
        }
        let notes = views.flatMap { $0.isNothing || isGrid ? $0.notes : [] }
        if !notes.isEmpty { node.notes = notes }
        switch arrangement {
        case nil, .row, .column, .gridRow, .grid, .layers, .fitting, .cells:
            var isLine = true
            switch arrangement {
            case .grid, .layers, .fitting, .cells: isLine = false
            default: break
            }
            node.parts = ContainerParts(container: container, modified: modified, views: views, isLine: isLine) {
                engine(children: $0, arrangement: arrangement, container: container, modified: modified)
            }
        default: break
        }
        return node
    }

    private static func node(_ children: [LayoutEngineBox], _ arrangement: StackArrangement?) -> LayoutEngineBox {
        // Read what comes from the graph now, so that measuring and drawing only use values.
        switch arrangement {
        case nil:
            return line(children, horizontal: false, spacing: nil, guide: HorizontalAlignment.center.guide,
                        isContainer: children.count > 1)
        case .row(let spacing, let alignment, let mirrored):
            return line(mirrored() ? children.reversed() : children, horizontal: true, spacing: spacing(),
                        guide: alignment().guide)
        case .column(let spacing, let alignment):
            return line(children, horizontal: false, spacing: spacing(), guide: alignment().guide)
        case .gridRow(let alignment):
            return .gridRow(children.flatMap { $0.gridCells ?? [$0] }, alignment: alignment())
        case .grid(let spacing, let columnSpacing, let alignment):
            let rows = children.flatMap { $0.gridRows ?? [$0] }.filter { !$0.isNothing && $0.gridCells?.isEmpty != true }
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

    /// - Parameter isContainer: Whether it is more than the only view in a place.
    private static func line(
        _ children: [LayoutEngineBox],
        horizontal: Bool,
        spacing: CGFloat?,
        guide: GuideKey,
        isContainer: Bool = true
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
        /// Without a breadth on offer, the children are offered the one of the line, so that they can be as broad.
        let placed = LastValue<PlacedSize, (sizes: [LayoutSize], insets: [Double])>()
        func arrange(_ size: LayoutSize, _ proposal: ProposedLayoutSize) -> (sizes: [LayoutSize], insets: [Double]) {
            placed.value(for: PlacedSize(size: size, proposal: proposal)) {
                var proposal = proposal
                if isContainer {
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
            if drawing.isInLazyStack || line.present.contains(where: { $0.lazyRows != nil }) { Graph.noteRead() }
            let breadth = horizontal ? proposal.height ?? frame.height : proposal.width ?? frame.width
            var hidden: [(node: LayoutEngineBox, frame: LayoutRect)] = []
            func gap(_ index: Int) -> Double { index < line.gaps.count ? line.gaps[index] : line.average }
            var pins: PinnedSections?, pinned: [(LayoutEngineBox, [DisplayListItem])] = []
            if drawing.isInLazyStack, !drawing.pinned.isEmpty, let area = drawing.pinningArea {
                var start = horizontal ? frame.origin.x : frame.origin.y
                pins = PinnedSections(zip(line.present, sizes).enumerated().map { index, view in
                    defer { start += main(view.1) + gap(index) }
                    return (view.0, start, start + main(view.1))
                }, drawing.pinned, seen: horizontal ? (area.minX, area.maxX) : (area.minY, area.maxY))
            }
            for (index, ((child, size), inset)) in zip(zip(line.present, sizes), crossInsets).enumerated() {
                let spacing = gap(index)
                if let shift = pins?.shifts[index] {
                    // Over what goes by, and as something that is not in the line.
                    let along = offset + shift
                    var inside = drawing
                    inside.isInLazyStack = false
                    pinned.append((child, inside.draw { child.items(in: horizontal
                        ? LayoutRect(x: frame.origin.x + along, y: frame.origin.y + inset, width: size.width, height: size.height)
                        : LayoutRect(x: frame.origin.x + inset, y: frame.origin.y + along, width: size.width, height: size.height)) }))
                    offset += main(size) + spacing
                    continue
                }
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
            return inDrawingOrder(parts) + inDrawingOrder(pinned) + drawing.standing(for: hidden, at: frame.origin)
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
        rowSpacing: CGFloat?,
        columnSpacing: CGFloat?,
        alignment: Alignment
    ) -> LayoutEngineBox {
        let grid = GridNode(rows: rows, rowSpacing: rowSpacing, columnSpacing: columnSpacing, alignment: alignment)
        let node = LayoutEngineBox(measure: { grid.size($0) }, place: { frame, proposal in
            inDrawingOrder(grid.place(in: frame, proposal).map { ($0.node, $0.node.items(in: $0.rect)) })
        })
        node.spacingSource = .made { .line(rows, horizontal: false) }
        node.mergedGuides = { [weak node] key, size in
            let parts = grid.place(in: LayoutRect(size: size), node?.proposal(for: size) ?? ProposedLayoutSize(size))
            return LayoutEngineBox.merged(key, of: parts.map(\.node), in: parts.map(\.rect))
        }
        return node
    }

    private static func layers(_ all: [LayoutEngineBox], alignment: Alignment) -> LayoutEngineBox {
        let children = all.filter { !$0.isNothing }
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

        let placed = LastValue<LayoutSize, (sizes: [LayoutSize], origins: [LayoutPoint])>()
        /// The children are proposed the size of the stack, so that shapes grow to the largest of them.
        func arranged(_ size: LayoutSize) -> (sizes: [LayoutSize], origins: [LayoutPoint]) {
            placed.value(for: size) {
                let sizes = children.map { $0.size(ProposedLayoutSize(size)) }
                return (sizes, arrange(children, counts, sizes).origins)
            }
        }
        let node = LayoutEngineBox(measure: { proposal in
            arrange(leading, leading.map { _ in true }, leading.map { $0.size(proposal) }).extent
        }, place: { frame, _ in
            let (sizes, origins) = arranged(frame.size)
            return inDrawingOrder(zip(zip(children, sizes), origins).map { pair, origin in
                let (child, size) = pair
                return (child, child.items(in: LayoutRect(x: frame.origin.x + origin.x, y: frame.origin.y + origin.y,
                                                          width: size.width, height: size.height)))
            })
        })
        node.spacingSource = .made { .layers(children) }
        node.mergedGuides = { key, size in
            let (sizes, origins) = arranged(size)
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
