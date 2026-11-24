import Foundation

/// A modifier that layers a secondary view behind a primary view.
@frozen public struct _BackgroundModifier<Background: View>: ViewModifier, Equatable where Background: Equatable {
    public typealias Body = Never

    public var background: Background
    public var alignment: Alignment

    @inlinable public init(background: Background, alignment: Alignment = .center) {
        self.background = background
        self.alignment = alignment
    }

    public static func == (lhs: _BackgroundModifier<Background>, rhs: _BackgroundModifier<Background>) -> Bool {
        lhs.background == rhs.background && lhs.alignment == rhs.alignment
    }
}

/// A modifier that layers a secondary view in front of a primary view.
@frozen public struct _OverlayModifier<Overlay: View>: ViewModifier, Equatable where Overlay: Equatable {
    public typealias Body = Never

    public var overlay: Overlay
    public var alignment: Alignment

    @inlinable public init(overlay: Overlay, alignment: Alignment = .center) {
        self.overlay = overlay
        self.alignment = alignment
    }

    public static func == (lhs: _OverlayModifier<Overlay>, rhs: _OverlayModifier<Overlay>) -> Bool {
        lhs.overlay == rhs.overlay && lhs.alignment == rhs.alignment
    }
}

/// A modifier that paints a shape style behind a view within a shape.
@frozen public struct _BackgroundShapeModifier<Style: ShapeStyle, Bounds: Shape>: ViewModifier {
    public typealias Body = Never

    public var style: Style
    public var shape: Bounds
    public var fillStyle: FillStyle

    @inlinable public init(style: Style, shape: Bounds, fillStyle: FillStyle = FillStyle()) {
        self.style = style
        self.shape = shape
        self.fillStyle = fillStyle
    }
}

/// A modifier that paints a shape style in front of a view within a shape.
@frozen public struct _OverlayShapeModifier<Style: ShapeStyle, Bounds: Shape>: ViewModifier {
    public typealias Body = Never

    public var style: Style
    public var shape: Bounds
    public var fillStyle: FillStyle

    @inlinable public init(style: Style, shape: Bounds, fillStyle: FillStyle = FillStyle()) {
        self.style = style
        self.shape = shape
        self.fillStyle = fillStyle
    }
}

/// A modifier that changes the opacity of a view.
@frozen public struct _OpacityEffect: ViewModifier, Equatable, Animatable {
    public typealias Body = Never

    public var opacity: Double

    @inlinable public init(opacity: Double) {
        self.opacity = opacity
    }

    public var animatableData: Double {
        get { opacity }
        set { opacity = newValue }
    }

    public static func == (lhs: _OpacityEffect, rhs: _OpacityEffect) -> Bool {
        lhs.opacity == rhs.opacity
    }
}

/// A modifier that clips a view to a shape.
@frozen public struct _ClipEffect<ClipShape: Shape>: ViewModifier, Animatable {
    public typealias Body = Never

    public var shape: ClipShape
    public var style: FillStyle

    @inlinable public init(shape: ClipShape, style: FillStyle = FillStyle()) {
        self.shape = shape
        self.style = style
    }

    public var animatableData: ClipShape.AnimatableData {
        get { shape.animatableData }
        set { shape.animatableData = newValue }
    }
}

/// A modifier that masks a view using another view.
@frozen public struct _MaskEffect<Mask: View>: ViewModifier {
    public typealias Body = Never

    public var mask: Mask

    @inlinable public init(mask: Mask) {
        self.mask = mask
    }
}

/// A modifier that adds a drop or inner shadow to a view.
@frozen public struct _ShadowEffect: ViewModifier, Equatable {
    public typealias Body = Never

    public var color: Color
    public var radius: CGFloat
    public var offset: CGSize

    @inlinable public init(color: Color, radius: CGFloat, offset: CGSize) {
        self.color = color
        self.radius = radius
        self.offset = offset
    }

    public static func == (lhs: _ShadowEffect, rhs: _ShadowEffect) -> Bool {
        lhs.color == rhs.color && lhs.radius == rhs.radius && lhs.offset.width == rhs.offset.width && lhs.offset.height == rhs.offset.height
    }
}

/// A shadow style representation.
public struct ShadowStyle: Equatable, Sendable {
    public var color: Color
    public var radius: CGFloat
    public var x: CGFloat
    public var y: CGFloat
    public var isInner: Bool

    public init(color: Color, radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0, isInner: Bool = false) {
        self.color = color
        self.radius = radius
        self.x = x
        self.y = y
        self.isInner = isInner
    }

    public static func drop(color: Color = Color(red: 0, green: 0, blue: 0, opacity: 0.33), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> ShadowStyle {
        ShadowStyle(color: color, radius: radius, x: x, y: y, isInner: false)
    }

    public static func inner(color: Color = Color(red: 0, green: 0, blue: 0, opacity: 0.55), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> ShadowStyle {
        ShadowStyle(color: color, radius: radius, x: x, y: y, isInner: true)
    }
}

/// The prominence of a background.
public struct BackgroundProminence: Hashable, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let standard = BackgroundProminence(rawValue: 0)
    public static let increased = BackgroundProminence(rawValue: 1)
}

/// A shape style representing the background style.
@frozen public struct BackgroundStyle: ShapeStyle {
    @inlinable public init() {}
}

/// Trait key for z-index ordering.
public struct ZIndexTraitKey: Sendable {
    public static var defaultValue: Double { 0.0 }
}
