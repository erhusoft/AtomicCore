import AtomicGraph

/// A type-erased instance of the layout protocol (`SwiftUI.AnyLayout`).
public struct AnyLayout: Layout {
    private let _sizeThatFits: @Sendable (ProposedLayoutSize, LayoutSubviews) -> LayoutSize
    private let _placeSubviews: @Sendable (LayoutRect, ProposedLayoutSize, LayoutSubviews) -> Void
    /// The layout this one stands for.
    let base: any Layout

    public init<L: Layout>(_ layout: L) {
        self.base = (layout as? AnyLayout)?.base ?? layout
        self._sizeThatFits = { proposal, subviews in
            var cache = layout.makeCache(subviews: subviews)
            return layout.sizeThatFits(proposal: proposal, subviews: subviews, cache: &cache)
        }
        self._placeSubviews = { bounds, proposal, subviews in
            var cache = layout.makeCache(subviews: subviews)
            layout.placeSubviews(in: bounds, proposal: proposal, subviews: subviews, cache: &cache)
        }
    }

    public func sizeThatFits(
        proposal: ProposedLayoutSize,
        subviews: LayoutSubviews,
        cache: inout Void
    ) -> LayoutSize {
        _sizeThatFits(proposal, subviews)
    }

    public func placeSubviews(
        in bounds: LayoutRect,
        proposal: ProposedLayoutSize,
        subviews: LayoutSubviews,
        cache: inout Void
    ) {
        _placeSubviews(bounds, proposal, subviews)
    }
}

/// A description of an item in a grid layout (`SwiftUI.GridItem`).
public struct GridItem: Sendable, Hashable {
    /// The size characteristics of a grid item (`SwiftUI.GridItem.Size`).
    public enum Size: Sendable, Hashable {
        case fixed(Double)
        case flexible(minimum: Double = 10, maximum: Double = .infinity)
        case adaptive(minimum: Double, maximum: Double = .infinity)
    }

    public var size: Size
    public var spacing: Double?
    public var alignment: Alignment?

    public init(
        _ size: Size = .flexible(),
        spacing: Double? = nil,
        alignment: Alignment? = nil
    ) {
        self.size = size
        self.spacing = spacing
        self.alignment = alignment
    }
}
