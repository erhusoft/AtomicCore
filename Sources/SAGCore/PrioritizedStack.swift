/// A horizontal stack that honours layout priority. Each child first gets its minimum width; the space left over goes to
/// the children in descending priority, each one offered everything that remains [O, FASE7 §3, measured: width 80 gives
/// the priority-0 child 10 and the priority-1 child 70; at 200 the split is 10 and 190]. Whether a child with a maximum
/// stops early is [?], not measured.
@_spi(Host) public enum PrioritizedStack {
    /// A new engine that lays out `children` side by side with `spacing`, honouring priorities.
    @_spi(Host) public static func horizontal(children: [PrioritizedChild], spacing: Double) -> LayoutEngineBox {
        LayoutEngineBox { proposal in
            guard !children.isEmpty else { return LayoutSize(width: 0, height: 0) }
            let gaps = spacing * Double(children.count - 1)

            guard let width = proposal.width else {
                var total = gaps
                var tallest = 0.0
                for child in children {
                    let measured = child.engine.size(ProposedLayoutSize(width: nil, height: proposal.height))
                    total += measured.width
                    tallest = max(tallest, measured.height)
                }
                return LayoutSize(width: total, height: tallest)
            }

            let minimums = children.map { $0.engine.size(ProposedLayoutSize(width: 0, height: proposal.height)).width }
            var widths = minimums
            var remaining = width - gaps - minimums.reduce(0, +)
            let order = children.indices.sorted { lhs, rhs in
                children[lhs].priority != children[rhs].priority
                    ? children[lhs].priority > children[rhs].priority
                    : lhs < rhs
            }
            for index in order where remaining > 0 {
                let got = children[index].engine.size(
                    ProposedLayoutSize(width: minimums[index] + remaining, height: proposal.height)
                ).width
                widths[index] = got
                remaining -= got - minimums[index]
            }

            var tallest = 0.0
            for (index, child) in children.enumerated() {
                let measured = child.engine.size(ProposedLayoutSize(width: widths[index], height: proposal.height))
                tallest = max(tallest, measured.height)
            }
            return LayoutSize(width: widths.reduce(0, +) + gaps, height: tallest)
        }
    }
}
