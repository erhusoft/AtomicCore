/// A stack along one axis: children one after the other with `spacing` between them. The main axis adds up the
/// children's sizes plus spacing; the cross axis takes the largest child. A proposed size on the main axis is shared
/// equally after spacing [?, Apple's priority rules are not measured yet; the equal share is measured for horizontal siblings of equal priority (40/40 at 80, 100/100 at 200), and is unmeasured for the vertical axis.]
@_spi(Host) public enum StackLayout {
    /// A new engine that lays out `children` side by side with `spacing`.
    @_spi(Host) public static func horizontal(children: [LayoutEngineBox], spacing: Double) -> LayoutEngineBox {
        LayoutEngineBox { proposal in
            let measured = measure(children: children, spacing: spacing, mainProposal: proposal.width,
                                   crossProposal: proposal.height, horizontalAxis: true)
            return LayoutSize(width: measured.main, height: measured.cross)
        }
    }

    /// A new engine that lays out `children` one above the other with `spacing`.
    @_spi(Host) public static func vertical(children: [LayoutEngineBox], spacing: Double) -> LayoutEngineBox {
        LayoutEngineBox { proposal in
            let measured = measure(children: children, spacing: spacing, mainProposal: proposal.height,
                                   crossProposal: proposal.width, horizontalAxis: false)
            return LayoutSize(width: measured.cross, height: measured.main)
        }
    }

    private static func measure(children: [LayoutEngineBox], spacing: Double, mainProposal: CGFloat?,
                                crossProposal: CGFloat?, horizontalAxis: Bool)
        -> (main: Double, cross: Double) {
        guard !children.isEmpty else { return (0, 0) }
        let gaps = spacing * Double(children.count - 1)
        let share: CGFloat? = mainProposal.map { max(0, ($0 - gaps) / Double(children.count)) }
        var mainTotal = 0.0
        var crossMax = 0.0
        for child in children {
            let proposal = horizontalAxis
                ? ProposedLayoutSize(width: share, height: crossProposal)
                : ProposedLayoutSize(width: crossProposal, height: share)
            let measured = child.size(proposal)
            mainTotal += horizontalAxis ? measured.width : measured.height
            crossMax = max(crossMax, horizontalAxis ? measured.height : measured.width)
        }
        return (mainTotal + gaps, crossMax)
    }
}
