import Foundation

// MARK: - _AnyLinearGradient

/// A type-erased linear gradient configuration.
public struct _AnyLinearGradient: ShapeStyle, Equatable, Sendable {
    public var stops: [Gradient.Stop]
    public var startPoint: UnitPoint
    public var endPoint: UnitPoint

    public init(stops: [Gradient.Stop], startPoint: UnitPoint, endPoint: UnitPoint) {
        self.stops = stops
        self.startPoint = startPoint
        self.endPoint = endPoint
    }
}

// MARK: - _AnyRadialGradient

/// A type-erased radial gradient configuration.
public struct _AnyRadialGradient: ShapeStyle, Equatable, Sendable {
    public var stops: [Gradient.Stop]
    public var center: UnitPoint
    public var startRadius: CGFloat
    public var endRadius: CGFloat

    public init(stops: [Gradient.Stop], center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) {
        self.stops = stops
        self.center = center
        self.startRadius = startRadius
        self.endRadius = endRadius
    }
}

// MARK: - _AnyAngularGradient

/// A type-erased angular (conic) gradient configuration.
public struct _AnyAngularGradient: ShapeStyle, Equatable, Sendable {
    public var stops: [Gradient.Stop]
    public var center: UnitPoint
    public var startAngle: Angle
    public var endAngle: Angle

    public init(stops: [Gradient.Stop], center: UnitPoint, startAngle: Angle, endAngle: Angle) {
        self.stops = stops
        self.center = center
        self.startAngle = startAngle
        self.endAngle = endAngle
    }
}

// MARK: - _AnyEllipticalGradient

/// A type-erased elliptical gradient configuration.
public struct _AnyEllipticalGradient: ShapeStyle, Equatable, Sendable {
    public var stops: [Gradient.Stop]
    public var center: UnitPoint
    public var startRadiusFraction: CGFloat
    public var endRadiusFraction: CGFloat

    public init(stops: [Gradient.Stop], center: UnitPoint, startRadiusFraction: CGFloat, endRadiusFraction: CGFloat) {
        self.stops = stops
        self.center = center
        self.startRadiusFraction = startRadiusFraction
        self.endRadiusFraction = endRadiusFraction
    }
}

// MARK: - _AnchoredShapeStyle

/// A shape style anchored to specific spatial layout bounds.
public struct _AnchoredShapeStyle<Style: ShapeStyle>: ShapeStyle, Sendable where Style: Sendable {
    public var style: Style
    public var bounds: LayoutRect

    public init(style: Style, bounds: LayoutRect) {
        self.style = style
        self.bounds = bounds
    }
}
