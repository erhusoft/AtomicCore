/// A horizontal stack: children side by side with `spacing` between them. Width is the sum of the children's widths
/// plus spacing, height is the tallest child. A proposed width is shared equally after spacing [?, Apple's priority
/// rules are not measured yet; the equal share is a conservative placeholder].
@_spi(Host) public enum StackLayout {
    /// A new engine that lays out `children` horizontally with `spacing`.
    @_spi(Host) public static func horizontal(children: [LayoutEngineBox], spacing: Double) -> LayoutEngineBox {
        LayoutEngineBox { proposal in
            guard !children.isEmpty else { return LayoutSize(width: 0, height: 0) }
            let gaps = spacing * Double(children.count - 1)
            let childWidth = proposal.width.map { max(0, ($0 - gaps) / Double(children.count)) }
            var totalWidth = 0.0
            var maxHeight = 0.0
            for child in children {
                let measured = child.size(ProposedLayoutSize(width: childWidth, height: proposal.height))
                totalWidth += measured.width
                maxHeight = max(maxHeight, measured.height)
            }
            return LayoutSize(width: totalWidth + gaps, height: maxHeight)
        }
    }
}
