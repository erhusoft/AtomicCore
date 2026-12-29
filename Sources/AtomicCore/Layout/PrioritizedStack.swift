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
        let count = children.count
        guard count > 0 else { return Layout(widths: [], heights: [], tallest: 0) }
        let horizontal = axis == .horizontal
        let mainProposal = horizontal ? proposal.width : proposal.height
        let crossProposal = horizontal ? proposal.height : proposal.width

        @inline(__always)
        func propose(_ main: CGFloat?) -> ProposedLayoutSize {
            horizontal
                ? ProposedLayoutSize(width: main, height: crossProposal)
                : ProposedLayoutSize(width: crossProposal, height: main)
        }
        @inline(__always)
        func mainSize(_ size: LayoutSize) -> Double { horizontal ? size.width : size.height }
        @inline(__always)
        func crossSize(_ size: LayoutSize) -> Double { horizontal ? size.height : size.width }

        if count == 1 {
            let offered = (mainProposal.map { $0.isFinite ? max(0, $0) : $0 })
            let s = children[0].engine.size(propose(offered))
            let cross = crossSize(s)
            return Layout(widths: [mainSize(s)], heights: [cross], tallest: cross)
        }

        if let available = mainProposal, available.isFinite {
            let gaps = spacing * Double(count - 1)
            var widths = Array(repeating: 0.0, count: count)
            var heights = Array(repeating: 0.0, count: count)
            var tallest = 0.0

            withUnsafeTemporaryAllocation(of: Double.self, capacity: count * 2) { doubles in
                withUnsafeTemporaryAllocation(of: Int.self, capacity: count) { order in
                    let minimums = doubles.baseAddress!
                    let flexibility = minimums + count
                    var minSum = 0.0
                    let zeroProp = propose(0)
                    let infProp = propose(.infinity)
                    for i in 0..<count {
                        let m = mainSize(children[i].engine.size(zeroProp))
                        minimums[i] = m
                        minSum += m
                        flexibility[i] = mainSize(children[i].engine.size(infProp)) - m
                        order[i] = i
                    }

                    @inline(__always)
                    func comesBefore(_ lhs: Int, _ rhs: Int) -> Bool {
                        let lp = children[lhs].priority, rp = children[rhs].priority
                        if lp != rp { return lp > rp }
                        let lf = flexibility[lhs], rf = flexibility[rhs]
                        if lf != rf { return lf < rf }
                        if lf == .infinity, minimums[lhs] != minimums[rhs] { return minimums[lhs] > minimums[rhs] }
                        return lhs < rhs
                    }

                    if count <= 16 {
                        for i in 1..<count {
                            let key = order[i]
                            var j = i - 1
                            while j >= 0 && comesBefore(key, order[j]) {
                                order[j + 1] = order[j]
                                j -= 1
                            }
                            order[j + 1] = key
                        }
                    } else {
                        var mutableOrder = order
                        mutableOrder.sort(by: comesBefore)
                    }

                    var remaining = available - gaps - minSum
                    var start = 0
                    while start < count {
                        let groupPriority = children[order[start]].priority
                        var end = start + 1
                        var groupMinSum = minimums[order[start]]
                        while end < count, children[order[end]].priority == groupPriority {
                            groupMinSum += minimums[order[end]]
                            end += 1
                        }
                        var space = remaining + groupMinSum
                        let groupCount = end - start
                        for pos in 0..<groupCount {
                            let index = order[start + pos]
                            let share = max(0, space / Double(groupCount - pos))
                            let measured = children[index].engine.size(propose(share))
                            let w = mainSize(measured)
                            let h = crossSize(measured)
                            widths[index] = w
                            heights[index] = h
                            if h > tallest { tallest = h }
                            space -= w
                        }
                        remaining = space
                        start = end
                    }
                }
            }
            return Layout(widths: widths, heights: heights, tallest: tallest)
        } else {
            var widths: [Double] = []
            var heights: [Double] = []
            widths.reserveCapacity(count)
            heights.reserveCapacity(count)
            var tallest = 0.0
            let prop = propose(mainProposal)
            for i in 0..<count {
                let s = children[i].engine.size(prop)
                widths.append(mainSize(s))
                let cross = crossSize(s)
                heights.append(cross)
                if cross > tallest { tallest = cross }
            }
            return Layout(widths: widths, heights: heights, tallest: tallest)
        }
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
