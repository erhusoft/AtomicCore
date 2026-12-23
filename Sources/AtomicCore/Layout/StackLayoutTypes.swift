/// What a stack used as a `Layout` keeps between measuring and placing: the node a stack view has, whose children say
/// where they were put instead of drawing (`SwiftUI._StackLayoutCache`).
public struct _StackLayoutCache {
    fileprivate final class Places {
        var rects: [LayoutRect?] = []
    }
    fileprivate let places = Places()
    fileprivate let node: LayoutEngineBox

    fileprivate init(_ subviews: LayoutSubviews, _ arrangement: StackArrangement) {
        let places = places
        node = StackNode.engine(children: subviews.enumerated().map { index, subview in
            let child = LayoutEngineBox(priority: subview.priority, measure: { subview.engine.size($0) }, draw: { frame in
                if places.rects.indices.contains(index) { places.rects[index] = frame }
                return []
            })
            child.inheritTraits(from: subview.engine)
            return child
        }, arrangement: arrangement)
    }

    fileprivate func place(_ subviews: LayoutSubviews, in bounds: LayoutRect) {
        places.rects = Array(repeating: nil, count: subviews.count)
        _ = node.items(in: bounds)
        for (subview, rect) in zip(subviews, places.rects) {
            guard let rect else { continue }
            subview.place(at: rect.origin, proposal: ProposedLayoutSize(rect.size))
        }
        places.rects = []
    }
}

/// A layout that arranges its views as one of the stacks does.
public protocol _ArrangedLayout: Layout where Cache == _StackLayoutCache {
    func _makeCache(subviews: LayoutSubviews) -> _StackLayoutCache
}

extension _ArrangedLayout {
    public func makeCache(subviews: LayoutSubviews) -> _StackLayoutCache { _makeCache(subviews: subviews) }

    public func updateCache(_ cache: inout _StackLayoutCache, subviews: LayoutSubviews) {
        cache = _makeCache(subviews: subviews)
    }

    public func sizeThatFits(
        proposal: ProposedLayoutSize, subviews: LayoutSubviews, cache: inout _StackLayoutCache
    ) -> LayoutSize {
        subviews.isEmpty ? .zero : cache.node.size(proposal)
    }

    public func placeSubviews(
        in bounds: LayoutRect, proposal: ProposedLayoutSize, subviews: LayoutSubviews, cache: inout _StackLayoutCache
    ) {
        cache.place(subviews, in: bounds)
    }

    public func spacing(subviews: LayoutSubviews, cache: inout _StackLayoutCache) -> ViewSpacing {
        ViewSpacing(cache.node.spacing)
    }

    public func explicitAlignment(
        of guide: HorizontalAlignment, in bounds: LayoutRect, proposal: ProposedLayoutSize, subviews: LayoutSubviews,
        cache: inout _StackLayoutCache
    ) -> CGFloat? {
        cache.node.dimensions(bounds.size)[explicit: guide]
    }

    public func explicitAlignment(
        of guide: VerticalAlignment, in bounds: LayoutRect, proposal: ProposedLayoutSize, subviews: LayoutSubviews,
        cache: inout _StackLayoutCache
    ) -> CGFloat? {
        cache.node.dimensions(bounds.size)[explicit: guide]
    }
}

/// The internal layout implementation for horizontal stacks (`SwiftUI._HStackLayout`).
@frozen public struct _HStackLayout: _ArrangedLayout, Animatable, Sendable {
    public typealias AnimatableData = EmptyAnimatableData

    public var alignment: VerticalAlignment
    public var spacing: CGFloat?

    @inlinable public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil) {
        self.alignment = alignment
        self.spacing = spacing
    }

    public func _makeCache(subviews: LayoutSubviews) -> _StackLayoutCache {
        _StackLayoutCache(subviews, .row(spacing: { spacing }, alignment: { alignment }))
    }
}

/// The internal layout implementation for vertical stacks (`SwiftUI._VStackLayout`).
@frozen public struct _VStackLayout: _ArrangedLayout, Animatable, Sendable {
    public typealias AnimatableData = EmptyAnimatableData

    public var alignment: HorizontalAlignment
    public var spacing: CGFloat?

    @inlinable public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil) {
        self.alignment = alignment
        self.spacing = spacing
    }

    public func _makeCache(subviews: LayoutSubviews) -> _StackLayoutCache {
        _StackLayoutCache(subviews, .column(spacing: { spacing }, alignment: { alignment }))
    }
}

/// The internal layout implementation for depth stacks (`SwiftUI._ZStackLayout`).
@frozen public struct _ZStackLayout: _ArrangedLayout, Animatable, Sendable {
    public typealias AnimatableData = EmptyAnimatableData

    public var alignment: Alignment

    @inlinable public init(alignment: Alignment = .center) {
        self.alignment = alignment
    }

    public func _makeCache(subviews: LayoutSubviews) -> _StackLayoutCache {
        _StackLayoutCache(subviews, .layers(alignment: { alignment }))
    }
}

/// A layout that arranges views horizontally (`SwiftUI.HStackLayout`).
@frozen public struct HStackLayout: _ArrangedLayout, Animatable, Sendable {
    public typealias AnimatableData = EmptyAnimatableData

    public var alignment: VerticalAlignment
    public var spacing: CGFloat?

    @inlinable public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil) {
        self.alignment = alignment
        self.spacing = spacing
    }

    public func _makeCache(subviews: LayoutSubviews) -> _StackLayoutCache {
        _HStackLayout(alignment: alignment, spacing: spacing)._makeCache(subviews: subviews)
    }
}

/// A layout that arranges views vertically (`SwiftUI.VStackLayout`).
@frozen public struct VStackLayout: _ArrangedLayout, Animatable, Sendable {
    public typealias AnimatableData = EmptyAnimatableData

    public var alignment: HorizontalAlignment
    public var spacing: CGFloat?

    @inlinable public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil) {
        self.alignment = alignment
        self.spacing = spacing
    }

    public func _makeCache(subviews: LayoutSubviews) -> _StackLayoutCache {
        _VStackLayout(alignment: alignment, spacing: spacing)._makeCache(subviews: subviews)
    }
}

/// A layout that overlays views on top of each other (`SwiftUI.ZStackLayout`).
@frozen public struct ZStackLayout: _ArrangedLayout, Animatable, Sendable {
    public typealias AnimatableData = EmptyAnimatableData

    public var alignment: Alignment

    @inlinable public init(alignment: Alignment = .center) {
        self.alignment = alignment
    }

    public func _makeCache(subviews: LayoutSubviews) -> _StackLayoutCache {
        _ZStackLayout(alignment: alignment)._makeCache(subviews: subviews)
    }
}

/// A layout that arranges views in rows and columns (`SwiftUI.GridLayout`).
@frozen public struct GridLayout: _ArrangedLayout, Animatable, Sendable {
    public typealias AnimatableData = EmptyAnimatableData

    public var alignment: Alignment
    public var horizontalSpacing: CGFloat?
    public var verticalSpacing: CGFloat?

    @inlinable public init(alignment: Alignment = .center, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil) {
        self.alignment = alignment
        self.horizontalSpacing = horizontalSpacing
        self.verticalSpacing = verticalSpacing
    }

    public func _makeCache(subviews: LayoutSubviews) -> _StackLayoutCache {
        _StackLayoutCache(subviews, .grid(spacing: { verticalSpacing }, columnSpacing: { Double(horizontalSpacing ?? 8) },
                                          alignment: { alignment }))
    }
}
