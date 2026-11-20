/// A horizontal stack that honours layout priority. Each child first gets its minimum width; the space left over goes to
/// the children in descending priority, each one offered everything that remains [O, FASE7 §3, measured: width 80 gives
/// the priority-0 child 10 and the priority-1 child 70; at 200 the split is 10 and 190]. Whether a child with a maximum
/// stops early is [?], not measured.
@_spi(Host) public enum PrioritizedStack {
    /// The resolved widths and heights of the children for one proposal.
    @_spi(Host) public struct Layout {
        /// Width given to each child, in order.
        @_spi(Host) public let widths: [Double]
        /// Height of each child at its width, in order.
        @_spi(Host) public let heights: [Double]
        /// Height of the tallest child.
        @_spi(Host) public let tallest: Double
    }

    /// Resolves the widths of `children` for `proposal`, with `spacing` between them.
    @_spi(Host) public static func resolve(children: [PrioritizedChild], spacing: Double,
                                           proposal: ProposedLayoutSize) -> Layout {
        let gaps = spacing * Double(max(0, children.count - 1))
        var widths: [Double]

        if let width = proposal.width {
            let minimums = children.map { $0.engine.size(ProposedLayoutSize(width: 0, height: proposal.height)).width }
            widths = minimums
            var remaining = width - gaps - minimums.reduce(0, +)
            let order = children.indices.sorted { lhs, rhs in
                children[lhs].priority != children[rhs].priority
                    ? children[lhs].priority > children[rhs].priority
                    : lhs < rhs
            }
            var start = 0
            while start < order.count {
                var end = start
                while end < order.count, children[order[end]].priority == children[order[start]].priority {
                    end += 1
                }
                let group = Array(order[start..<end])
                for (position, index) in group.enumerated() where remaining > 0 {
                    let share = remaining / Double(group.count - position)
                    let got = children[index].engine.size(
                        ProposedLayoutSize(width: minimums[index] + share, height: proposal.height)
                    ).width
                    widths[index] = got
                    remaining -= got - minimums[index]
                }
                start = end
            }
        } else {
            widths = children.map { $0.engine.size(ProposedLayoutSize(width: nil, height: proposal.height)).width }
        }

        var heights: [Double] = []
        heights.reserveCapacity(children.count)
        var tallest = 0.0
        for (index, child) in children.enumerated() {
            let height = child.engine.size(ProposedLayoutSize(width: widths[index], height: proposal.height)).height
            heights.append(height)
            tallest = max(tallest, height)
        }
        return Layout(widths: widths, heights: heights, tallest: tallest)
    }

    /// A new engine that lays out `children` side by side with `spacing`, honouring priorities.
    @_spi(Host) public static func horizontal(children: [PrioritizedChild], spacing: Double) -> LayoutEngineBox {
        LayoutEngineBox { proposal in
            guard !children.isEmpty else { return LayoutSize(width: 0, height: 0) }
            let resolved = resolve(children: children, spacing: spacing, proposal: proposal)
            let gaps = spacing * Double(children.count - 1)
            return LayoutSize(width: resolved.widths.reduce(0, +) + gaps, height: resolved.tallest)
        }
    }

    /// Origins of the children along the row, each centred vertically in the tallest child [?, the centring is the same
    /// assumed default as `StackPlacement`].
    @_spi(Host) public static func placements(children: [PrioritizedChild], spacing: Double,
                                              proposal: ProposedLayoutSize) -> [LayoutPoint] {
        guard !children.isEmpty else { return [] }
        let resolved = resolve(children: children, spacing: spacing, proposal: proposal)
        var origins: [LayoutPoint] = []
        origins.reserveCapacity(children.count)
        var cursor = 0.0
        for index in children.indices {
            origins.append(LayoutPoint(x: cursor, y: (resolved.tallest - resolved.heights[index]) / 2))
            cursor += resolved.widths[index] + spacing
        }
        return origins
    }
}
