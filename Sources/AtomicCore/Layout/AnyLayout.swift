import Foundation
import AtomicGraph

/// A layout of any type, so that a view can change its layout and keep its content (`SwiftUI.AnyLayout`).
public struct AnyLayout: Layout {
    /// What the layout keeps between measuring and placing.
    public struct Cache {
        var value: Any
    }

    /// The layout this one stands for.
    let base: any Layout

    public init<L: Layout>(_ layout: L) {
        base = (layout as? AnyLayout)?.base ?? layout
    }

    /// Runs `body` with a layout and its own cache, kept inside the one of this layout.
    private func with<L: Layout, Result>(
        _ layout: L, _ cache: inout Cache, _ subviews: LayoutSubviews, _ body: (inout L.Cache) -> Result
    ) -> Result {
        var own = cache.value as? L.Cache ?? layout.makeCache(subviews: subviews)
        defer { cache.value = own }
        return body(&own)
    }

    public func makeCache(subviews: LayoutSubviews) -> Cache {
        func make<L: Layout>(_ layout: L) -> Cache { Cache(value: layout.makeCache(subviews: subviews)) }
        return make(base)
    }

    public func updateCache(_ cache: inout Cache, subviews: LayoutSubviews) {
        func update<L: Layout>(_ layout: L, _ cache: inout Cache) {
            with(layout, &cache, subviews) { layout.updateCache(&$0, subviews: subviews) }
        }
        update(base, &cache)
    }

    public func spacing(subviews: LayoutSubviews, cache: inout Cache) -> ViewSpacing {
        func spacing<L: Layout>(_ layout: L, _ cache: inout Cache) -> ViewSpacing {
            with(layout, &cache, subviews) { layout.spacing(subviews: subviews, cache: &$0) }
        }
        return spacing(base, &cache)
    }

    public func sizeThatFits(proposal: ProposedLayoutSize, subviews: LayoutSubviews, cache: inout Cache) -> LayoutSize {
        func size<L: Layout>(_ layout: L, _ cache: inout Cache) -> LayoutSize {
            with(layout, &cache, subviews) { layout.sizeThatFits(proposal: proposal, subviews: subviews, cache: &$0) }
        }
        return size(base, &cache)
    }

    public func placeSubviews(
        in bounds: LayoutRect, proposal: ProposedLayoutSize, subviews: LayoutSubviews, cache: inout Cache
    ) {
        func place<L: Layout>(_ layout: L, _ cache: inout Cache) {
            with(layout, &cache, subviews) {
                layout.placeSubviews(in: bounds, proposal: proposal, subviews: subviews, cache: &$0)
            }
        }
        place(base, &cache)
    }

    public func explicitAlignment(
        of guide: HorizontalAlignment, in bounds: LayoutRect, proposal: ProposedLayoutSize, subviews: LayoutSubviews,
        cache: inout Cache
    ) -> CGFloat? {
        func value<L: Layout>(_ layout: L, _ cache: inout Cache) -> CGFloat? {
            with(layout, &cache, subviews) {
                layout.explicitAlignment(of: guide, in: bounds, proposal: proposal, subviews: subviews, cache: &$0)
            }
        }
        return value(base, &cache)
    }

    public func explicitAlignment(
        of guide: VerticalAlignment, in bounds: LayoutRect, proposal: ProposedLayoutSize, subviews: LayoutSubviews,
        cache: inout Cache
    ) -> CGFloat? {
        func value<L: Layout>(_ layout: L, _ cache: inout Cache) -> CGFloat? {
            with(layout, &cache, subviews) {
                layout.explicitAlignment(of: guide, in: bounds, proposal: proposal, subviews: subviews, cache: &$0)
            }
        }
        return value(base, &cache)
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
    public var spacing: CGFloat?
    public var alignment: Alignment?

    public init(
        _ size: Size = .flexible(),
        spacing: CGFloat? = nil,
        alignment: Alignment? = nil
    ) {
        self.size = size
        self.spacing = spacing
        self.alignment = alignment
    }
}
