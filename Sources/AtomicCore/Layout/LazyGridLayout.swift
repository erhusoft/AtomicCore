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

    /// The tracks of `items` in `available` points. With no length on offer, they take what the widest cell asks for.
    private static func tracks(_ items: [GridItem], available: Double?, ideal: () -> Double) -> [Track] {
        func gap(_ item: GridItem) -> Double { item.spacing ?? 8 }
        var taken = items.dropLast().reduce(0) { $0 + gap($1) }
        var unsized = 0
        for item in items {
            if case .fixed(let length) = item.size { taken += length } else { unsized += 1 }
        }
        var free = available.map { max(0, $0 - taken) }
        let preferred = free == nil && unsized > 0 ? ideal() : 0

        /// An equal part of what is left.
        func share() -> Double {
            guard let left = free else { return preferred }
            return left / Double(unsized)
        }
        func use(_ length: Double) {
            free = free.map { max(0, $0 - length) }
            unsized -= 1
        }

        var tracks: [Track] = []
        for item in items {
            let alignment = item.alignment ?? .center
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
                let count = free == nil ? 1 : max(1, Int((room + gap(item)) / step))
                let each = (room - gap(item) * Double(count - 1)) / Double(count)
                let length = min(max(each, minimum), maximum)
                use(length * Double(count) + gap(item) * Double(count - 1))
                tracks += repeatElement(Track(length: length, gap: gap(item), alignment: alignment), count: count)
            }
        }
        return tracks
    }

    /// - Parameters:
    ///   - cells: The views of the grid, in order.
    ///   - vertical: Whether the grid grows downwards, with `items` as its columns.
    ///   - spacing: The gap between one line of cells and the next.
    ///   - factor: The share of the spare room across the grid that goes before its tracks.
    static func engine(
        cells: [LayoutEngineBox], items: [GridItem], vertical: Bool, spacing: Double, factor: Double,
        priority: Double
    ) -> LayoutEngineBox {
        let present = cells.filter(StackNode.isPresent)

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
        func solve(_ available: Double?) -> Solution {
            let tracks = tracks(items, available: available) {
                present.reduce(0) { max($0, across($1.size(ProposedLayoutSize.unspecified))) }
            }
            var lines: [Double] = []
            if !tracks.isEmpty {
                for (index, cell) in present.enumerated() {
                    let length = along(cell.size(proposal(tracks[index % tracks.count].length)))
                    if index % tracks.count == 0 {
                        lines.append(length)
                    } else {
                        lines[lines.count - 1] = max(lines[lines.count - 1], length)
                    }
                }
            }
            let breadth = tracks.reduce(0) { $0 + $1.length } + tracks.dropLast().reduce(0) { $0 + $1.gap }
            return Solution(
                tracks: tracks, lines: lines, across: breadth,
                along: lines.reduce(0, +) + spacing * Double(max(0, lines.count - 1)))
        }

        return LayoutEngineBox(priority: priority, measure: { proposed in
            let offered = vertical ? proposed.width : proposed.height
            let solution = solve(offered.flatMap { $0.isFinite ? $0 : nil })
            // The grid takes the whole breadth it is offered, and places its tracks inside it.
            let breadth = offered.flatMap { $0.isFinite ? max($0, solution.across) : nil } ?? solution.across
            return vertical
                ? LayoutSize(width: breadth, height: solution.along)
                : LayoutSize(width: solution.along, height: breadth)
        }, draw: { frame in
            let breadth = vertical ? frame.width : frame.height
            let solution = solve(breadth)
            var drawn: [DisplayListItem] = []
            var position = 0.0
            var offset = (breadth - solution.across) * factor
            for (index, cell) in present.enumerated() where !solution.tracks.isEmpty {
                let column = index % solution.tracks.count
                if column == 0, index > 0 {
                    position += solution.lines[index / solution.tracks.count - 1] + spacing
                    offset = (breadth - solution.across) * factor
                }
                let track = solution.tracks[column]
                let length = solution.lines[index / solution.tracks.count]
                let size = cell.size(proposal(track.length))
                let slot = vertical
                    ? LayoutSize(width: track.length, height: length)
                    : LayoutSize(width: length, height: track.length)
                drawn += cell.items(in: LayoutRect(
                    x: frame.origin.x + (vertical ? offset : position)
                        + (slot.width - size.width) * track.alignment.horizontal.factor,
                    y: frame.origin.y + (vertical ? position : offset)
                        + (slot.height - size.height) * track.alignment.vertical.factor,
                    width: size.width,
                    height: size.height))
                offset += track.length + track.gap
            }
            return drawn
        })
    }
}
