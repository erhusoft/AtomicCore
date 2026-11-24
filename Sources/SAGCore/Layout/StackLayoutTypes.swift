import Foundation
#if canImport(CoreFoundation)
import CoreFoundation
#endif

/// The layout cache for stack layouts (`SwiftUI._StackLayoutCache`).
public struct _StackLayoutCache: Sendable {
    public init() {}
}

/// The internal layout implementation for horizontal stacks (`SwiftUI._HStackLayout`).
@frozen public struct _HStackLayout: Layout, Animatable, Sendable {
    public typealias Cache = _StackLayoutCache
    public typealias AnimatableData = EmptyAnimatableData

    public var alignment: VerticalAlignment
    public var spacing: CGFloat?

    @inlinable public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil) {
        self.alignment = alignment
        self.spacing = spacing
    }

    public func makeCache(subviews: LayoutSubviews) -> _StackLayoutCache {
        _StackLayoutCache()
    }

    public func updateCache(_ cache: inout _StackLayoutCache, subviews: LayoutSubviews) {}

    public func sizeThatFits(
        proposal: ProposedLayoutSize,
        subviews: LayoutSubviews,
        cache: inout _StackLayoutCache
    ) -> LayoutSize {
        guard !subviews.isEmpty else {
            return LayoutSize(width: 0, height: 0)
        }

        let effectiveSpacing = spacing ?? 8.0
        var totalWidth: Double = 0
        var maxHeight: Double = 0

        var index = 0
        while index < subviews.count {
            let subview = subviews[index]
            let childProposal = ProposedLayoutSize(width: nil, height: proposal.height)
            let childSize = subview.sizeThatFits(childProposal)

            totalWidth += childSize.width
            if childSize.height > maxHeight {
                maxHeight = childSize.height
            }
            if index > 0 {
                totalWidth += effectiveSpacing
            }
            index += 1
        }

        return LayoutSize(width: totalWidth, height: maxHeight)
    }

    public func placeSubviews(
        in bounds: LayoutRect,
        proposal: ProposedLayoutSize,
        subviews: LayoutSubviews,
        cache: inout _StackLayoutCache
    ) {
        let effectiveSpacing = spacing ?? 8.0
        var currentX = bounds.origin.x

        var index = 0
        while index < subviews.count {
            let subview = subviews[index]
            let childSize = subview.sizeThatFits(ProposedLayoutSize(width: nil, height: bounds.size.height))

            let y: Double
            if alignment == .top {
                y = bounds.origin.y
            } else if alignment == .bottom {
                y = bounds.origin.y + (bounds.size.height - childSize.height)
            } else {
                y = bounds.origin.y + (bounds.size.height - childSize.height) / 2.0
            }

            subview.place(at: LayoutPoint(x: currentX, y: y), proposal: ProposedLayoutSize(width: childSize.width, height: childSize.height))
            currentX += childSize.width + effectiveSpacing
            index += 1
        }
    }
}

/// The internal layout implementation for vertical stacks (`SwiftUI._VStackLayout`).
@frozen public struct _VStackLayout: Layout, Animatable, Sendable {
    public typealias Cache = _StackLayoutCache
    public typealias AnimatableData = EmptyAnimatableData

    public var alignment: HorizontalAlignment
    public var spacing: CGFloat?

    @inlinable public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil) {
        self.alignment = alignment
        self.spacing = spacing
    }

    public func makeCache(subviews: LayoutSubviews) -> _StackLayoutCache {
        _StackLayoutCache()
    }

    public func updateCache(_ cache: inout _StackLayoutCache, subviews: LayoutSubviews) {}

    public func sizeThatFits(
        proposal: ProposedLayoutSize,
        subviews: LayoutSubviews,
        cache: inout _StackLayoutCache
    ) -> LayoutSize {
        guard !subviews.isEmpty else {
            return LayoutSize(width: 0, height: 0)
        }

        let effectiveSpacing = spacing ?? 8.0
        var totalHeight: Double = 0
        var maxWidth: Double = 0

        var index = 0
        while index < subviews.count {
            let subview = subviews[index]
            let childProposal = ProposedLayoutSize(width: proposal.width, height: nil)
            let childSize = subview.sizeThatFits(childProposal)

            totalHeight += childSize.height
            if childSize.width > maxWidth {
                maxWidth = childSize.width
            }
            if index > 0 {
                totalHeight += effectiveSpacing
            }
            index += 1
        }

        return LayoutSize(width: maxWidth, height: totalHeight)
    }

    public func placeSubviews(
        in bounds: LayoutRect,
        proposal: ProposedLayoutSize,
        subviews: LayoutSubviews,
        cache: inout _StackLayoutCache
    ) {
        let effectiveSpacing = spacing ?? 8.0
        var currentY = bounds.origin.y

        var index = 0
        while index < subviews.count {
            let subview = subviews[index]
            let childSize = subview.sizeThatFits(ProposedLayoutSize(width: bounds.size.width, height: nil))

            let x: Double
            if alignment == .leading {
                x = bounds.origin.x
            } else if alignment == .trailing {
                x = bounds.origin.x + (bounds.size.width - childSize.width)
            } else {
                x = bounds.origin.x + (bounds.size.width - childSize.width) / 2.0
            }

            subview.place(at: LayoutPoint(x: x, y: currentY), proposal: ProposedLayoutSize(width: childSize.width, height: childSize.height))
            currentY += childSize.height + effectiveSpacing
            index += 1
        }
    }
}

/// The internal layout implementation for depth stacks (`SwiftUI._ZStackLayout`).
@frozen public struct _ZStackLayout: Layout, Animatable, Sendable {
    public typealias Cache = Void
    public typealias AnimatableData = EmptyAnimatableData

    public var alignment: Alignment

    @inlinable public init(alignment: Alignment = .center) {
        self.alignment = alignment
    }

    public func sizeThatFits(
        proposal: ProposedLayoutSize,
        subviews: LayoutSubviews,
        cache: inout Void
    ) -> LayoutSize {
        guard !subviews.isEmpty else {
            return LayoutSize(width: 0, height: 0)
        }

        var maxWidth: Double = 0
        var maxHeight: Double = 0

        var index = 0
        while index < subviews.count {
            let subview = subviews[index]
            let childSize = subview.sizeThatFits(proposal)
            if childSize.width > maxWidth {
                maxWidth = childSize.width
            }
            if childSize.height > maxHeight {
                maxHeight = childSize.height
            }
            index += 1
        }

        return LayoutSize(width: maxWidth, height: maxHeight)
    }

    public func placeSubviews(
        in bounds: LayoutRect,
        proposal: ProposedLayoutSize,
        subviews: LayoutSubviews,
        cache: inout Void
    ) {
        var index = 0
        while index < subviews.count {
            let subview = subviews[index]
            let childSize = subview.sizeThatFits(proposal)

            let x: Double
            if alignment.horizontal == .leading {
                x = bounds.origin.x
            } else if alignment.horizontal == .trailing {
                x = bounds.origin.x + (bounds.size.width - childSize.width)
            } else {
                x = bounds.origin.x + (bounds.size.width - childSize.width) / 2.0
            }

            let y: Double
            if alignment.vertical == .top {
                y = bounds.origin.y
            } else if alignment.vertical == .bottom {
                y = bounds.origin.y + (bounds.size.height - childSize.height)
            } else {
                y = bounds.origin.y + (bounds.size.height - childSize.height) / 2.0
            }

            subview.place(at: LayoutPoint(x: x, y: y), proposal: ProposedLayoutSize(width: childSize.width, height: childSize.height))
            index += 1
        }
    }
}

/// A layout that arranges views horizontally (`SwiftUI.HStackLayout`).
@frozen public struct HStackLayout: Layout, Animatable, Sendable {
    public typealias Cache = _StackLayoutCache
    public typealias AnimatableData = EmptyAnimatableData

    public var alignment: VerticalAlignment
    public var spacing: CGFloat?

    @inlinable public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil) {
        self.alignment = alignment
        self.spacing = spacing
    }

    public func makeCache(subviews: LayoutSubviews) -> _StackLayoutCache {
        _HStackLayout(alignment: alignment, spacing: spacing).makeCache(subviews: subviews)
    }

    public func updateCache(_ cache: inout _StackLayoutCache, subviews: LayoutSubviews) {
        _HStackLayout(alignment: alignment, spacing: spacing).updateCache(&cache, subviews: subviews)
    }

    public func sizeThatFits(
        proposal: ProposedLayoutSize,
        subviews: LayoutSubviews,
        cache: inout _StackLayoutCache
    ) -> LayoutSize {
        _HStackLayout(alignment: alignment, spacing: spacing).sizeThatFits(proposal: proposal, subviews: subviews, cache: &cache)
    }

    public func placeSubviews(
        in bounds: LayoutRect,
        proposal: ProposedLayoutSize,
        subviews: LayoutSubviews,
        cache: inout _StackLayoutCache
    ) {
        _HStackLayout(alignment: alignment, spacing: spacing).placeSubviews(in: bounds, proposal: proposal, subviews: subviews, cache: &cache)
    }
}

/// A layout that arranges views vertically (`SwiftUI.VStackLayout`).
@frozen public struct VStackLayout: Layout, Animatable, Sendable {
    public typealias Cache = _StackLayoutCache
    public typealias AnimatableData = EmptyAnimatableData

    public var alignment: HorizontalAlignment
    public var spacing: CGFloat?

    @inlinable public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil) {
        self.alignment = alignment
        self.spacing = spacing
    }

    public func makeCache(subviews: LayoutSubviews) -> _StackLayoutCache {
        _VStackLayout(alignment: alignment, spacing: spacing).makeCache(subviews: subviews)
    }

    public func updateCache(_ cache: inout _StackLayoutCache, subviews: LayoutSubviews) {
        _VStackLayout(alignment: alignment, spacing: spacing).updateCache(&cache, subviews: subviews)
    }

    public func sizeThatFits(
        proposal: ProposedLayoutSize,
        subviews: LayoutSubviews,
        cache: inout _StackLayoutCache
    ) -> LayoutSize {
        _VStackLayout(alignment: alignment, spacing: spacing).sizeThatFits(proposal: proposal, subviews: subviews, cache: &cache)
    }

    public func placeSubviews(
        in bounds: LayoutRect,
        proposal: ProposedLayoutSize,
        subviews: LayoutSubviews,
        cache: inout _StackLayoutCache
    ) {
        _VStackLayout(alignment: alignment, spacing: spacing).placeSubviews(in: bounds, proposal: proposal, subviews: subviews, cache: &cache)
    }
}

/// A layout that overlays views on top of each other (`SwiftUI.ZStackLayout`).
@frozen public struct ZStackLayout: Layout, Animatable, Sendable {
    public typealias Cache = Void
    public typealias AnimatableData = EmptyAnimatableData

    public var alignment: Alignment

    @inlinable public init(alignment: Alignment = .center) {
        self.alignment = alignment
    }

    public func sizeThatFits(
        proposal: ProposedLayoutSize,
        subviews: LayoutSubviews,
        cache: inout Void
    ) -> LayoutSize {
        _ZStackLayout(alignment: alignment).sizeThatFits(proposal: proposal, subviews: subviews, cache: &cache)
    }

    public func placeSubviews(
        in bounds: LayoutRect,
        proposal: ProposedLayoutSize,
        subviews: LayoutSubviews,
        cache: inout Void
    ) {
        _ZStackLayout(alignment: alignment).placeSubviews(in: bounds, proposal: proposal, subviews: subviews, cache: &cache)
    }
}
