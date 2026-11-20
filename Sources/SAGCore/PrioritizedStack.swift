/// A stack that honours layout priority on either axis. Each child first gets its minimum along the main axis; the
/// space left over goes to the children in descending priority, and children of equal priority share what is left
/// equally [O, FASE7 §3: measured in SwiftUI for both axes: priority 0 and 1 at 80 gives 10 and 70; two equal children
/// at 80 give 40 and 40]. Whether a child with a maximum stops early is [?], not measured.
@_spi(Host) public enum PrioritizedStack {
    /// The resolved sizes of the children for one proposal.
    @_spi(Host) public struct Layout {
        /// Main-axis size of each child, in order (width for horizontal, height for vertical).
        @_spi(Host) public let widths: [Double]
        /// Cross-axis size of each child at its main-axis size, in order.
        @_spi(Host) public let heights: [Double]
        /// Largest cross-axis size.
        @_spi(Host) public let tallest: Double
    }

    /// Resolves the main-axis sizes of `children` for `proposal`, with `spacing` between them.
    @_spi(Host) public static func resolve(children: [PrioritizedChild], spacing: Double,
                                           proposal: ProposedLayoutSize, axis: StackAxis = .horizontal) -> Layout {
        let horizontal = axis == .horizontal
        let gaps = spacing * Double(max(0, children.count - 1))
        let mainProposal = horizontal ? proposal.width : proposal.height
        let crossProposal = horizontal ? proposal.height : proposal.width

        func propose(_ main: Double?) -> ProposedLayoutSize {
            horizontal
                ? ProposedLayoutSize(width: main, height: crossProposal)
                : ProposedLayoutSize(width: crossProposal, height: main)
        }
        func mainSize(_ size: LayoutSize) -> Double { horizontal ? size.width : size.height }
        func crossSize(_ size: LayoutSize) -> Double { horizontal ? size.height : size.width }

        var widths: [Double]
        if let available = mainProposal {
            let minimums = children.map { mainSize($0.engine.size(propose(0))) }
            widths = minimums
            var remaining = available - gaps - minimums.reduce(0, +)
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
                    let got = mainSize(children[index].engine.size(propose(minimums[index] + share)))
                    widths[index] = got
                    remaining -= got - minimums[index]
                }
                start = end
            }
        } else {
            widths = children.map { mainSize($0.engine.size(propose(nil))) }
        }

        var heights: [Double] = []
        heights.reserveCapacity(children.count)
        var tallest = 0.0
        for (index, child) in children.enumerated() {
            let cross = crossSize(child.engine.size(propose(widths[index])))
            heights.append(cross)
            tallest = max(tallest, cross)
        }
        return Layout(widths: widths, heights: heights, tallest: tallest)
    }

    /// A new engine that lays out `children` along `axis` with `spacing`, honouring priorities.
    @_spi(Host) public static func engine(children: [PrioritizedChild], spacing: Double,
                                          axis: StackAxis) -> LayoutEngineBox {
        LayoutEngineBox { proposal in
            guard !children.isEmpty else { return LayoutSize(width: 0, height: 0) }
            let resolved = resolve(children: children, spacing: spacing, proposal: proposal, axis: axis)
            let gaps = spacing * Double(children.count - 1)
            let main = resolved.widths.reduce(0, +) + gaps
            return axis == .horizontal
                ? LayoutSize(width: main, height: resolved.tallest)
                : LayoutSize(width: resolved.tallest, height: main)
        }
    }

    /// A new engine that lays out `children` side by side with `spacing`, honouring priorities.
    @_spi(Host) public static func horizontal(children: [PrioritizedChild], spacing: Double) -> LayoutEngineBox {
        engine(children: children, spacing: spacing, axis: .horizontal)
    }

    /// Origins of the children along the row, each centred on the cross axis in the tallest child (measured for the
    /// horizontal axis; the vertical analogue is assumed).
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
