import AtomicGraph
import Foundation

// MARK: - _BlendModeEffect

/// An internal view modifier applying a layer blend mode.
public struct _BlendModeEffect: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    public var blendMode: BlendMode

    public init(blendMode: BlendMode) {
        self.blendMode = blendMode
    }

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _BlendModeShapeStyle

/// An internal shape style wrapping an underlying style with a compositing blend mode.
public struct _BlendModeShapeStyle<Style: ShapeStyle>: ShapeStyle, Sendable where Style: Sendable {
    public var style: Style
    public var blendMode: BlendMode

    public init(style: Style, blendMode: BlendMode) {
        self.style = style
        self.blendMode = blendMode
    }
}

// MARK: - _BlurEffect

/// A modifier that applies a Gaussian blur to a view (`SwiftUI._BlurEffect`).
///
/// The view is drawn apart and blurred as a whole; a radius of zero or less leaves it as it is.
public struct _BlurEffect: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    public typealias Body = Never

    public var radius: CGFloat
    public var opaque: Bool

    public init(radius: CGFloat, opaque: Bool = false) {
        self.radius = radius
        self.opaque = opaque
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_BlurEffect>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, in: inputs) { child in
            let blur = value.value
            guard blur.radius > 0 else { return child }
            return child.surrounded(identity: displayIdentity(value.id)) { area in
                (.beginBlur(radius: Double(blur.radius), isOpaque: blur.opaque), area)
            }
        }
        return outputs
    }
}

nonisolated extension View {
    /// Blurs this view by `radius` points. An opaque blur keeps the view's edges from fading.
    nonisolated public func blur(radius: CGFloat, opaque: Bool = false) -> some View {
        modifier(_BlurEffect(radius: radius, opaque: opaque))
    }
}

// MARK: - _BrightnessEffect

/// An internal view modifier adjusting the brightness of rendered content.
public struct _BrightnessEffect: _ColorMatrixModifier, Equatable, Sendable {
    public var amount: Double

    public init(amount: Double) {
        self.amount = amount
    }

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _ColorInvertEffect

/// An internal view modifier that inverts the colors of visual content.
public struct _ColorInvertEffect: _ColorMatrixModifier, Equatable, Sendable {
    public init() {}

    public func body(content: Content) -> some View {
        content
    }
}
