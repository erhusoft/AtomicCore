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

    /// A node that pads `child` and draws it inside the insets.
    static func node(child: LayoutEngineBox, insets: LayoutInsets) -> LayoutEngineBox {
        let padded = engine(child: child, insets: insets)
        func region(_ frame: LayoutRect) -> LayoutRect {
            LayoutRect(
                x: frame.origin.x + insets.leading,
                y: frame.origin.y + insets.top,
                width: max(0, frame.width - insets.horizontal),
                height: max(0, frame.height - insets.vertical))
        }
        let node = LayoutEngineBox(measure: { padded.size($0) }, draw: { frame in
            child.items(in: region(frame))
        })
        node.forwardGuides(of: child) { region(LayoutRect(size: $0)) }
        node.spacingSource = .node(child, keeping: untouched(by: insets))
        return node
    }

    /// The edges where the space that the child wants is still the one around the insets.
    static func untouched(by insets: LayoutInsets) -> Edge.Set {
        var edges: Edge.Set = []
        if insets.top == 0 { edges.insert(.top) }
        if insets.bottom == 0 { edges.insert(.bottom) }
        if insets.leading == 0 { edges.insert(.leading) }
        if insets.trailing == 0 { edges.insert(.trailing) }
        return edges
    }
}
