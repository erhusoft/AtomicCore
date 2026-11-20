/// Adds insets around a child: the size is the child's size plus the insets, and the child is proposed the proposal
/// minus the insets, keeping `nil` where the proposal is unspecified [O, FASE7 §1 `_PaddingLayout`].
@_spi(Host) public enum PaddingLayout {
    /// A new engine that pads `child` by `insets`.
    @_spi(Host) public static func engine(child: LayoutEngineBox, insets: LayoutInsets) -> LayoutEngineBox {
        LayoutEngineBox { proposal in
            let inner = ProposedLayoutSize(
                width: proposal.width.map { max(0, $0 - insets.horizontal) },
                height: proposal.height.map { max(0, $0 - insets.vertical) }
            )
            let measured = child.size(inner)
            return LayoutSize(width: measured.width + insets.horizontal, height: measured.height + insets.vertical)
        }
    }
}
