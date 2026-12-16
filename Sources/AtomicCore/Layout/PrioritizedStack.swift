/// A stack that honours layout priority on either axis. Each child first gets its minimum along the main axis; the
/// space left over goes to the children in descending priority, and children of equal priority share what is left
/// equally [O, FASE7 §3: measured in SwiftUI for both axes: priority 0 and 1 at 80 gives 10 and 70; two equal children
/// at 80 give 40 and 40]. Among equal priorities the least flexible child is served first, so that what it leaves goes
/// to the ones that can use it [?, not measured here].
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
        if let available = mainProposal, available.isFinite {
            let minimums = children.map { mainSize($0.engine.size(propose(0))) }
            widths = minimums
            var remaining = available - gaps - minimums.reduce(0, +)
            // Only children that compete for space need to be ordered by how flexible they are.
            let flexibility = children.indices.map { index in
                children.count > 1 ? mainSize(children[index].engine.size(propose(.infinity))) - minimums[index] : 0
            }
            let order = children.indices.sorted { lhs, rhs in
                if children[lhs].priority != children[rhs].priority {
                    return children[lhs].priority > children[rhs].priority
                }
                return flexibility[lhs] != flexibility[rhs] ? flexibility[lhs] < flexibility[rhs] : lhs < rhs
            }
            var start = 0
            while start < order.count {
                var end = start
                while end < order.count, children[order[end]].priority == children[order[start]].priority {
                    end += 1
                }
                let group = Array(order[start..<end])
                // The group shares what is free plus the minimums it was already holding.
                var space = remaining + group.reduce(0) { $0 + minimums[$1] }
                for (position, index) in group.enumerated() {
                    let share = max(minimums[index], space / Double(group.count - position))
                    let got = mainSize(children[index].engine.size(propose(share)))
                    widths[index] = got
                    space -= got
                }
                remaining = space
                start = end
            }
        } else {
            widths = children.map { mainSize($0.engine.size(propose(mainProposal))) }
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
