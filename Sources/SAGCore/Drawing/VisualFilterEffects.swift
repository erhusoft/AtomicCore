import Foundation

// MARK: - _BlendModeEffect

/// An internal view modifier applying a layer blend mode.
public struct _BlendModeEffect: ViewModifier, Equatable, Sendable {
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

/// An internal view modifier applying Gaussian blur to visual content.
public struct _BlurEffect: ViewModifier, Equatable, Sendable {
    public var radius: CGFloat
    public var opaque: Bool

    public init(radius: CGFloat, opaque: Bool = false) {
        self.radius = radius
        self.opaque = opaque
    }

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _BrightnessEffect

/// An internal view modifier adjusting the brightness of rendered content.
public struct _BrightnessEffect: ViewModifier, Equatable, Sendable {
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
public struct _ColorInvertEffect: ViewModifier, Equatable, Sendable {
    public init() {}

    public func body(content: Content) -> some View {
        content
    }
}
