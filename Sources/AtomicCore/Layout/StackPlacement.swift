/// Origins of the children of a stack: along the main axis each child follows the previous one plus `spacing`; across
/// the cross axis each child is centred in the stack's extent [?, centring is the default alignment assumed here, not
/// measured against SwiftUI].
@_spi(Host) public enum StackPlacement {
    /// Origins for a horizontal stack, one per child, in order.
    @_spi(Host) public static func horizontal(children: [LayoutEngineBox], spacing: Double,
                                              proposal: ProposedLayoutSize) -> [LayoutPoint] {
        place(children: children, spacing: spacing, proposal: proposal, horizontalAxis: true)
    }

    /// Origins for a vertical stack, one per child, in order.
    @_spi(Host) public static func vertical(children: [LayoutEngineBox], spacing: Double,
                                            proposal: ProposedLayoutSize) -> [LayoutPoint] {
        place(children: children, spacing: spacing, proposal: proposal, horizontalAxis: false)
    }

    private static func place(children: [LayoutEngineBox], spacing: Double, proposal: ProposedLayoutSize,
                              horizontalAxis: Bool) -> [LayoutPoint] {
        guard !children.isEmpty else { return [] }
        let gaps = spacing * Double(children.count - 1)
        let mainProposal = horizontalAxis ? proposal.width : proposal.height
        let crossProposal = horizontalAxis ? proposal.height : proposal.width
        let share: CGFloat? = mainProposal.map { max(0, ($0 - gaps) / Double(children.count)) }

        var sizes: [LayoutSize] = []
        sizes.reserveCapacity(children.count)
        var crossExtent = 0.0
        for child in children {
            let childProposal = horizontalAxis
                ? ProposedLayoutSize(width: share, height: crossProposal)
                : ProposedLayoutSize(width: crossProposal, height: share)
            let measured = child.size(childProposal)
            sizes.append(measured)
            crossExtent = max(crossExtent, horizontalAxis ? measured.height : measured.width)
        }

        var origins: [LayoutPoint] = []
        origins.reserveCapacity(children.count)
        var cursor = 0.0
        for measured in sizes {
            if horizontalAxis {
                origins.append(LayoutPoint(x: cursor, y: (crossExtent - measured.height) / 2))
                cursor += measured.width + spacing
            } else {
                origins.append(LayoutPoint(x: (crossExtent - measured.width) / 2, y: cursor))
                cursor += measured.height + spacing
            }
        }
        return origins
    }
}
