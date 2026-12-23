/// The layout of `LazyVGrid` and `LazyHGrid`. The grid has lines of a given thickness across it, columns in a vertical
/// grid and rows in a horizontal one, and the cells fill one line after another in order.
enum LazyGridLayout {
    /// A column or a row once the adaptive items are spread out.
    private struct Track {
        var length: Double
        /// The gap after it.
        var gap: Double
        var alignment: Alignment
    }

    /// The tracks of `items` in `available` points. An item with no alignment of its own uses `alignment`.
    private static func tracks(
        _ items: [GridItem], alignment inherited: Alignment, available: Double
    ) -> [Track] {
        func gap(_ item: GridItem) -> Double { item.spacing ?? 8 }
        var taken = items.dropLast().reduce(0) { $0 + gap($1) }
        var unsized = 0
        for item in items {
            if case .fixed(let length) = item.size { taken += length } else { unsized += 1 }
        }
        var free = max(0, available - taken)

        /// An equal part of what is left.
        func share() -> Double { free / Double(unsized) }
        func use(_ length: Double) {
            free = max(0, free - length)
            unsized -= 1
        }

        var tracks: [Track] = []
        for item in items {
            let alignment = item.alignment ?? inherited
            switch item.size {
            case .fixed(let length):
                tracks.append(Track(length: length, gap: gap(item), alignment: alignment))
            case .flexible(let minimum, let maximum):
                let length = min(max(share(), minimum), maximum)
                use(length)
                tracks.append(Track(length: length, gap: gap(item), alignment: alignment))
            case .adaptive(let minimum, let maximum):
                let room = share()
                let step = max(1, minimum + gap(item))
                let count = max(1, Int((room + gap(item)) / step))
                let each = (room - gap(item) * Double(count - 1)) / Double(count)
                // Only a single one may be left with less than its minimum: it takes what there is.
                let length = min(each, maximum)
                use(length * Double(count) + gap(item) * Double(count - 1))
                tracks += repeatElement(Track(length: length, gap: gap(item), alignment: alignment), count: count)
            }
        }
        return tracks
    }

    /// The distance between the lines of a grid that sets none: what the cells of a column want between them.
    private static func gap(in cells: [LayoutEngineBox], items: [GridItem], vertical: Bool) -> Double {
        guard vertical, let first = cells.first else { return NodeSpacing.standard }
        let isAdaptive = items.contains { if case .adaptive = $0.size { true } else { false } }
        // How many columns fit is not known yet: the first cell stands for all.
        guard !isAdaptive, cells.count > items.count, !items.isEmpty else {
            return first.spacing.bottom.distance(to: first.spacing.top)
        }
        return zip(cells, cells.dropFirst(items.count)).prefix(items.count).reduce(0) {
            max($0, $1.0.spacing.bottom.distance(to: $1.1.spacing.top))
        }
    }

    /// - Parameters:
    ///   - cells: The views of the grid, in order.
    ///   - vertical: Whether the grid grows downwards, with `items` as its columns.
    ///   - spacing: The gap between one line of cells and the next.
    ///   - alignment: Where the tracks go in the spare room across the grid, and the cells in their tracks.
    static func engine(
        cells: [LayoutEngineBox], items: [GridItem], vertical: Bool, spacing given: CGFloat?, alignment: Alignment,
        priority: Double
    ) -> LayoutEngineBox {
        let present = cells.filter(StackNode.isPresent)
        // The cells that a lazy `ForEach` has not made are there too, `run` being the first of those they are with.
        var slots: [(cell: LayoutEngineBox, span: LazyRowSpan?, run: Int)] = []
        for cell in present {
            guard let span = cell.lazyRows else { slots.append((cell, nil, slots.count)); continue }
            // The first lines say how far apart all of them are.
            span.rows.leading = max(1, items.count * 2)
            let first = slots.count
            for _ in span.positions { slots.append((cell, span, first)) }
        }
        // Without a spacing the lines are as far apart as their cells want, the same distance for all of them.
        let spacing = given.map { Double($0) } ?? gap(in: present, items: items, vertical: vertical)
        let factor = vertical ? alignment.horizontal.factor : alignment.vertical.factor

        func across(_ size: LayoutSize) -> Double { vertical ? size.width : size.height }
        func along(_ size: LayoutSize) -> Double { vertical ? size.height : size.width }
        func proposal(_ length: Double) -> ProposedLayoutSize {
            vertical ? ProposedLayoutSize(width: length, height: nil) : ProposedLayoutSize(width: nil, height: length)
        }

        struct Solution {
            var tracks: [Track]
            /// The length of each line of cells along the grid.
            var lines: [Double]
            var across: Double
            var along: Double
        }
        /// Without a breadth on offer, the one of the first line of cells at their ideal sizes.
        func breadth(_ offered: CGFloat?) -> Double {
            if let offered, offered.isFinite { return offered }
            return present.prefix(items.count).reduce(0) { $0 + across($1.size(.unspecified)) }
                + items.dropLast().reduce(0) { $0 + ($1.spacing ?? 8) }
        }
        func solve(_ available: Double) -> Solution {
            let tracks = tracks(items, alignment: alignment, available: available)
            var lines: [Double] = []
            if !tracks.isEmpty {
                // A line with no cell made is as long as the others are on average.
                var unmade: [Int] = []
                var hasMade = false
                for (index, slot) in slots.enumerated() {
                    let column = index % tracks.count
                    if column == 0 {
                        lines.append(0)
                        hasMade = false
                    }
                    let breadth = tracks[column].length
                    let length = slot.span?.isMade != false ? along(slot.cell.size(proposal(breadth)))
                        : slot.span?.knownLength(of: index - slot.run, breadth: breadth)
                    if let length {
                        hasMade = true
                        lines[lines.count - 1] = max(lines[lines.count - 1], length)
                    }
                    if !hasMade, column == tracks.count - 1 || index == slots.count - 1 { unmade.append(lines.count - 1) }
                }
                if !unmade.isEmpty, lines.count > unmade.count {
                    let average = lines.reduce(0, +) / Double(lines.count - unmade.count)
                    for line in unmade { lines[line] = average }
                }
            }
            let across = tracks.reduce(0) { $0 + $1.length } + tracks.dropLast().reduce(0) { $0 + $1.gap }
            let along = CGFloat(lines.reduce(0, +) + spacing * Double(max(0, lines.count - 1))).wholePoints
            return Solution(tracks: tracks, lines: lines, across: across, along: along)
        }

        let node = LayoutEngineBox(priority: priority, measure: { proposed in
            let offered = breadth(vertical ? proposed.width : proposed.height)
            let solution = solve(offered)
            // The grid takes the whole breadth it is offered, and places its tracks inside it.
            let breadth = max(offered, solution.across)
            return vertical
                ? LayoutSize(width: breadth, height: solution.along)
                : LayoutSize(width: solution.along, height: breadth)
        }, draw: { frame in
            let breadth = vertical ? frame.width : frame.height
            let solution = solve(breadth)
            var drawn: [DisplayListItem] = []
            let drawing = LazyDrawing.current
            var hidden: [(node: LayoutEngineBox, frame: LayoutRect)] = []
            var position = 0.0
            var offset = (breadth - solution.across) * factor
            // Where each slot is, for the cells that are not made.
            var frames: [LayoutRect] = []
            for (index, (cell, span, run)) in slots.enumerated() where !solution.tracks.isEmpty {
                let column = index % solution.tracks.count
                if column == 0, index > 0 {
                    position += solution.lines[index / solution.tracks.count - 1] + spacing
                    offset = (breadth - solution.across) * factor
                }
                let track = solution.tracks[column]
                let length = solution.lines[index / solution.tracks.count]
                let corner = LayoutPoint(x: frame.origin.x + (vertical ? offset : position),
                                         y: frame.origin.y + (vertical ? position : offset))
                let slot = vertical
                    ? LayoutSize(width: track.length, height: length)
                    : LayoutSize(width: length, height: track.length)
                offset += track.length + track.gap
                let place = LayoutRect(origin: corner, size: slot)
                if let span {
                    drawing.scroll?.place(span.isMade ? span : span.row(index - run), in: place, breadth: track.length,
                                          vertical: vertical, spacing: spacing, drawing: drawing)
                    if !span.isMade {
                        frames.append(place)
                        if index == slots.count - 1 || slots[index + 1].run != run {
                            let run = frames
                            frames = []
                            if let whole = cell.lazyRows { drawn.append(unmadeRowsItem(whole, at: run[0].origin) { run[$0] }) }
                        }
                        continue
                    }
                }
                // As long as its line, so that what grows fills it.
                let size = cell.size(proposing: slot)
                let region = LayoutRect(
                    x: corner.x + (slot.width - size.width) * track.alignment.horizontal.factor,
                    y: corner.y + (slot.height - size.height) * track.alignment.vertical.factor,
                    width: size.width,
                    height: size.height)
                if drawing.hides(region) {
                    hidden.append((cell, region))
                } else {
                    drawn += cell.items(in: region)
                }
            }
            return drawn + drawing.standing(for: hidden, at: frame.origin)
        })
        node.spacingSource = .standard
        return node
    }
}
