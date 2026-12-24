import AtomicGraph
import Foundation

// MARK: - _IgnoredByLayoutEffect

/// An internal view modifier allowing a view to be ignored by its parent layout.
public struct _IgnoredByLayoutEffect: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    public init() {}

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _ImplicitShapeStyle

/// An internal shape style representing the implicit foreground style context.
public struct _ImplicitShapeStyle: ShapeStyle, Equatable, Sendable {
    public init() {}
}

// MARK: - _InsetViewModifier

/// An internal view modifier applying edge insets.
public struct _InsetViewModifier: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    public var insets: EdgeInsets

    public init(insets: EdgeInsets) {
        self.insets = insets
    }

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _MaskAlignmentEffect

/// An internal view modifier aligning a mask relative to content.
public struct _MaskAlignmentEffect: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    public var alignment: Alignment

    public init(alignment: Alignment) {
        self.alignment = alignment
    }

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _PositionLayout

/// An internal view modifier positioning content at absolute coordinates.
public struct _PositionLayout: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    public var position: CGPoint

    public init(position: CGPoint) {
        self.position = position
    }

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_PositionLayout>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let point = modifier.value
        wrapNode(&outputs, inputs: inputs) { child, _ in
            let center = point.value.position
            // The modifier takes the whole proposal, and centers its child on the point.
            let node = LayoutEngineBox(measure: { proposal in
                let size = child.size(proposal)
                return LayoutSize(width: proposal.width ?? size.width, height: proposal.height ?? size.height)
            }, draw: { frame in
                let size = child.size(proposing: frame.size)
                return child.items(in: LayoutRect(
                    x: frame.origin.x + Double(center.x) - size.width / 2,
                    y: frame.origin.y + Double(center.y) - size.height / 2,
                    width: size.width, height: size.height))
            })
            node.spacingSource = .standard
            return node
        }
        return outputs
    }
}

// MARK: - _OpacityShapeStyle

/// An internal shape style wrapping another style with an opacity value.
public struct _OpacityShapeStyle<Style: ShapeStyle>: ShapeStyle, Sendable where Style: Sendable {
    public var style: Style
    public var opacity: Double

    public init(style: Style, opacity: Double) {
        self.style = style
        self.opacity = opacity
    }
}

extension _OpacityShapeStyle: Equatable where Style: Equatable {}

// MARK: - _ShadowShapeStyle

/// An internal shape style augmenting another style with shadow parameters.
public struct _ShadowShapeStyle<Style: ShapeStyle>: ShapeStyle, Sendable where Style: Sendable {
    public var style: Style
    public var color: Color
    public var radius: CGFloat
    public var x: CGFloat
    public var y: CGFloat

    public init(style: Style, color: Color = Color.black, radius: CGFloat = 3.0, x: CGFloat = 0.0, y: CGFloat = 0.0) {
        self.style = style
        self.color = color
        self.radius = radius
        self.x = x
        self.y = y
    }

    var isInner = false

    public init(style: Style, shadowStyle: ShadowStyle) {
        self.style = style
        self.isInner = shadowStyle.isInner
        self.color = shadowStyle.color
        self.radius = shadowStyle.radius
        self.x = shadowStyle.x
        self.y = shadowStyle.y
    }
}

extension _ShadowShapeStyle: Equatable where Style: Equatable {}
