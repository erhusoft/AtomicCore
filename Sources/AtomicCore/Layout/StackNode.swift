/// The node of a container: measures its children and gives each one a region.
enum StackNode {
    /// - Parameters:
    ///   - children: The nodes of the parts, in order.
    ///   - arrangement: Where each part goes, or `nil` to draw every part at the origin.
    static func engine(children: [LayoutEngineBox], arrangement: StackArrangement?) -> LayoutEngineBox {
        // Read what comes from the graph now, so that measuring and drawing only use values.
        switch arrangement {
        case nil:
            let stacked = StackLayout.vertical(children: children, spacing: 0)
            return LayoutEngineBox(measure: { stacked.size($0) }, draw: { frame in
                inDrawingOrder(children.map { child in
                    let size = child.size(ProposedLayoutSize.unspecified)
                    return (child, child.items(in: LayoutRect(origin: frame.origin, size: size)))
                })
            })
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
        case .custom(let adapter):
            return adapter.engine(children: children)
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
        if size.width > 0 || size.height > 0 || child.items(in: LayoutRect(size: size)).contains(where: { $0.isDrawing }) {
            return true
        }
        let offered = child.size(ProposedLayoutSize(width: .infinity, height: .infinity))
        return offered.width > 0 || offered.height > 0
    }

    private static func line(
        _ children: [LayoutEngineBox],
        horizontal: Bool,
        spacing: Double,
        guide: GuideKey
    ) -> LayoutEngineBox {
        let present = children.filter(isPresent)

        func main(_ size: LayoutSize) -> Double { horizontal ? size.width : size.height }
        func cross(_ size: LayoutSize) -> Double { horizontal ? size.height : size.width }

        let prioritized = present.map { PrioritizedChild(engine: $0, priority: $0.priority) }

        /// The size of each child for a proposal of the whole line.
        func sizes(_ proposal: ProposedLayoutSize) -> [LayoutSize] {
            let resolved = PrioritizedStack.resolve(children: prioritized, spacing: spacing, proposal: proposal,
                                                    axis: horizontal ? .horizontal : .vertical)
            return zip(resolved.widths, resolved.heights).map { length, breadth in
                horizontal
                    ? LayoutSize(width: length, height: breadth)
                    : LayoutSize(width: breadth, height: length)
            }
        }

        /// The room a child takes along the line. A drawing without a height of its own still takes a line.
        func length(_ child: LayoutEngineBox, _ size: LayoutSize) -> Double {
            !horizontal && size.height <= 0 ? 22 : main(size)
        }

        /// How far across the line each child is moved so that their alignment guides meet, and the line's breadth.
        /// A child without a cross size of its own, such as a color, is not moved unless it sets the guide itself.
        func insets(_ sizes: [LayoutSize]) -> (insets: [Double], across: Double) {
            let guides = zip(present, sizes).map { child, size -> Double? in
                cross(size) > 0 || child.alignmentGuides[guide] != nil ? child.dimensions(size)[guide] : nil
            }
            let line = guides.compactMap { $0 }.max() ?? 0
            let insets = guides.map { $0.map { line - $0 } ?? 0 }
            let across = zip(insets, sizes).reduce(0) { max($0, $1.0 + cross($1.1)) }
            return (insets, across)
        }

        func total(_ sizes: [LayoutSize]) -> LayoutSize {
            let gaps = spacing * Double(max(0, present.count - 1))
            let along = zip(present, sizes).reduce(gaps) { $0 + main($1.1) }
            let across = insets(sizes).across
            return horizontal
                ? LayoutSize(width: along, height: across)
                : LayoutSize(width: across, height: along)
        }

        let placed = LastValue<LayoutSize, (sizes: [LayoutSize], insets: [Double])>()
        let node = LayoutEngineBox(measure: { total(sizes($0)) }, draw: { frame in
            let (sizes, crossInsets) = placed.value(for: frame.size) {
                let sizes = sizes(ProposedLayoutSize(width: frame.width, height: frame.height))
                return (sizes, insets(sizes).insets)
            }
            var offset = 0.0
            var parts: [(LayoutEngineBox, [DisplayListItem])] = []
            let drawing = LazyDrawing.current
            var hidden: [(node: LayoutEngineBox, frame: LayoutRect)] = []
            for ((child, size), inset) in zip(zip(present, sizes), crossInsets) {
                let region = horizontal
                    ? LayoutRect(x: frame.origin.x + offset, y: frame.origin.y + inset,
                                 width: size.width, height: size.height)
                    : LayoutRect(x: frame.origin.x + inset, y: frame.origin.y + offset,
                                 width: size.width, height: size.height)
                offset += length(child, size) + spacing
                if let span = child.lazyRows {
                    drawing.scroll?.place(span, in: region, vertical: !horizontal, spacing: spacing, drawing: drawing)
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
            return inDrawingOrder(parts) + drawing.standing(for: hidden, at: frame.origin)
        })
        node.isLine = true
        // The line's guide across it is where its children's guides meet; only register it as an explicit guide when
        // it is a non-geometric guide (baseline/custom) or a child actually sets an explicit guide for it.
        if !guide.isStandardGeometric || present.contains(where: { $0.alignmentGuides[guide] != nil }) {
            node.alignmentGuides[guide] = { dimensions in
                let proposal = horizontal
                    ? ProposedLayoutSize(width: nil, height: dimensions.height)
                    : ProposedLayoutSize(width: dimensions.width, height: nil)
                let sizes = sizes(proposal)
                let (crossInsets, _) = insets(sizes)
                for ((child, size), inset) in zip(zip(present, sizes), crossInsets)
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
        rowSpacing: Double,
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
        // A column behaves as one child that is as large as its largest cell. A cell over several columns does not
        // widen them.
        let columns = (0..<count).map { column in
            let cells = zip(rows, rowStarts).flatMap { row, starts -> [LayoutEngineBox] in
                guard let cells = row.gridCells, let starts else { return [] }
                return zip(cells, starts).compactMap { cell, start in
                    start == column && cell.gridColumnSpan == 1 ? cell : nil
                }
            }
            let widest = LayoutEngineBox(measure: { proposal in
                LayoutSize(width: cells.reduce(0) { max($0, $1.size(proposal).width) }, height: 0)
            }, draw: { _ in [] })
            return PrioritizedChild(engine: widest, priority: cells.reduce(0) { max($0, $1.priority) })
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
            let widths = PrioritizedStack.resolve(
                children: columns,
                spacing: columnSpacing,
                proposal: ProposedLayoutSize(width: proposal.width, height: nil)
            ).widths
            let cellsWidth = widths.reduce(0, +) + columnSpacing * Double(max(0, widths.count - 1))
            var width = cellsWidth
            let heights = zip(rows, rowStarts).map { row, starts -> Double in
                guard let cells = row.gridCells, let starts else {
                    let size = row.size(ProposedLayoutSize(width: proposal.width, height: nil))
                    width = max(width, size.width)
                    return size.height
                }
                return zip(cells, starts).reduce(0) { height, pair in
                    let span = spanWidth(widths, from: pair.1, count: pair.0.gridColumnSpan)
                    return max(height, pair.0.size(ProposedLayoutSize(width: span, height: nil)).height)
                }
            }
            let height = heights.reduce(0, +) + rowSpacing * Double(max(0, rows.count - 1))
            return Solution(columns: widths, heights: heights, size: LayoutSize(width: width, height: height))
        }

        return LayoutEngineBox(measure: { solve($0).size }, draw: { frame in
            let solution = solve(ProposedLayoutSize(width: frame.width, height: nil))
            var parts: [(LayoutEngineBox, [DisplayListItem])] = []
            var y = frame.origin.y
            for ((row, starts), height) in zip(zip(rows, rowStarts), solution.heights) {
                if let cells = row.gridCells, let starts {
                    let vertical = (row.gridRowAlignment ?? alignment.vertical).factor
                    for (cell, start) in zip(cells, starts) where start < solution.columns.count {
                        let column = spanWidth(solution.columns, from: start, count: cell.gridColumnSpan)
                        let size = cell.size(ProposedLayoutSize(width: column, height: height))
                        parts.append((cell, cell.items(in: LayoutRect(
                            x: frame.origin.x + columnOffset(solution.columns, start)
                                + max(0, column - size.width) * alignment.horizontal.factor,
                            y: y + max(0, height - size.height) * vertical,
                            width: size.width,
                            height: size.height))))
                    }
                } else {
                    let size = row.size(ProposedLayoutSize(width: frame.width, height: height))
                    parts.append((row, row.items(in: LayoutRect(
                        x: frame.origin.x + max(0, frame.width - size.width) * alignment.horizontal.factor,
                        y: y, width: size.width, height: size.height))))
                }
                y += height + rowSpacing
            }
            return inDrawingOrder(parts)
        })
    }

    private static func layers(_ children: [LayoutEngineBox], alignment: Alignment) -> LayoutEngineBox {
        let (hGuide, vGuide) = (alignment.horizontal.guide, alignment.vertical.guide)

        /// Where each child goes so that the guides of all of them meet, and the size of what they cover together.
        /// A child without a width or a height of its own is not moved along that axis.
        func arrange(_ sizes: [LayoutSize]) -> (origins: [LayoutPoint], extent: LayoutSize) {
            let dimensions = zip(children, sizes).map { $0.dimensions($1) }
            func axis(_ length: (LayoutSize) -> Double, _ guide: GuideKey) -> (line: Double, extent: Double) {
                let placed = zip(dimensions, sizes).filter { length($0.1) > 0 }
                let line = placed.map { $0.0[guide] }.max() ?? 0
                let extent = placed.map { line - $0.0[guide] + length($0.1) }.max() ?? 0
                return (line, max(extent, sizes.map(length).max() ?? 0))
            }
            let x = axis({ $0.width }, hGuide), y = axis({ $0.height }, vGuide)
            let origins = zip(dimensions, sizes).map { dims, size in
                LayoutPoint(x: size.width > 0 ? x.line - dims[hGuide] : 0,
                            y: size.height > 0 ? y.line - dims[vGuide] : 0)
            }
            return (origins, LayoutSize(width: x.extent, height: y.extent))
        }

        let placed = LastValue<LayoutSize, (sizes: [LayoutSize], origins: [LayoutPoint])>()
        return LayoutEngineBox(measure: { proposal in
            arrange(children.map { $0.size(proposal) }).extent
        }, draw: { frame in
            // Each child is proposed the size of the stack, so that shapes grow to the largest of them.
            let (sizes, origins) = placed.value(for: frame.size) {
                let sizes = children.map { $0.size(proposing: frame.size) }
                return (sizes, arrange(sizes).origins)
            }
            return inDrawingOrder(zip(zip(children, sizes), origins).map { pair, origin in
                let (child, size) = pair
                return (child, child.items(in: LayoutRect(x: frame.origin.x + origin.x, y: frame.origin.y + origin.y,
                                                          width: size.width, height: size.height)))
            })
        })
    }

}
