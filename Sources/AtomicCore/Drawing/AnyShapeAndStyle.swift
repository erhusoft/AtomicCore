import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(AtomicGraphics)
import AtomicGraphics
#endif

/// A type-erased shape value (`SwiftUI.AnyShape`).
public struct AnyShape: Shape, @unchecked Sendable {
    private let _path: (LayoutRect) -> Path
    private let _sizeThatFits: (ProposedLayoutSize) -> LayoutSize

    public init<S: Shape>(_ shape: S) {
        self._path = { rect in shape.path(in: rect) }
        self._sizeThatFits = { proposal in shape.sizeThatFits(proposal) }
    }

    public func path(in rect: LayoutRect) -> Path {
        _path(rect)
    }

    public func sizeThatFits(_ proposal: ProposedLayoutSize) -> LayoutSize {
        _sizeThatFits(proposal)
    }
}

/// A type-erased shape style (`SwiftUI.AnyShapeStyle`).
public struct AnyShapeStyle: ShapeStyle, Equatable, Sendable {
    var color: Color?
    var gradient: DisplayListContent?
    var emphasis: HierarchicalShapeStyle.Level?
    /// The radii of an elliptical gradient as fractions of the smaller side of what it fills.
    var radiusFractions: (start: Double, end: Double)?
    /// The shadow drawn under what the style fills.
    var shadow: ShadowStyle?
    /// The image an image paint tiles over what the style fills.
    var imagePaint: ImagePaint?

    public static func == (lhs: AnyShapeStyle, rhs: AnyShapeStyle) -> Bool {
        lhs.color == rhs.color && lhs.gradient == rhs.gradient && lhs.emphasis == rhs.emphasis
            && lhs.radiusFractions?.start == rhs.radiusFractions?.start
            && lhs.radiusFractions?.end == rhs.radiusFractions?.end && lhs.shadow == rhs.shadow
            && lhs.imagePaint == rhs.imagePaint
    }

    public init<S: ShapeStyle>(_ style: S) {
        if let erased = style as? AnyShapeStyle { self = erased; return }
        if let foreground = style as? ForegroundStyle { self = foreground.style; return }
        if let resolved = style as? Color.Resolved {
            self = AnyShapeStyle(Color(resolved))
            return
        }
        if let separator = style as? SeparatorShapeStyle {
            self = AnyShapeStyle(separator._resolve(in: EnvironmentValues()))
            return
        }
        if let elliptical = style as? EllipticalGradient {
            self = AnyShapeStyle(RadialGradient(gradient: elliptical.gradient, center: elliptical.center, startRadius: 0, endRadius: 1))
            radiusFractions = (elliptical.startRadiusFraction, elliptical.endRadiusFraction)
            return
        }
        if let shadowed = style as? any _ShadowedShapeStyle {
            self = shadowed._erasedWithShadow
            return
        }
        color = style as? Color
        emphasis = (style as? HierarchicalShapeStyle)?.level
        switch style {
        case let linear as LinearGradient:
            gradient = .linearGradient(startX: linear.startPoint.x, startY: linear.startPoint.y,
                endX: linear.endPoint.x, endY: linear.endPoint.y, stopCount: linear.gradient.stops.count,
                stops: linear.gradient.stops)
        case let radial as RadialGradient:
            gradient = .radialGradient(centerX: radial.center.x, centerY: radial.center.y, startRadius: radial.startRadius,
                endRadius: radial.endRadius, stops: radial.gradient.stops)
        case let angular as AngularGradient:
            gradient = angular.displayListContent
        case let any as AnyGradient:
            gradient = .linearGradient(startX: 0.5, startY: 0, endX: 0.5, endY: 1,
                                       stopCount: any.stops.count, stops: any.stops)
        default:
            gradient = nil
        }
    }

    func inheriting(_ base: AnyShapeStyle) -> AnyShapeStyle {
        guard let emphasis else { return self }
        guard let color = base.color else { return base }
        let factor: Double = switch emphasis {
        case .primary: 1
        case .secondary: 0.6
        case .tertiary: 0.35
        case .quaternary: 0.2
        case .quinary: 0.1
        }
        return AnyShapeStyle(color.opacity(factor))
    }

    public func _apply(to shape: inout any Shape) {}
}

/// A style that draws a shadow under another style.
protocol _ShadowedShapeStyle {
    var _erasedWithShadow: AnyShapeStyle { get }
}

extension _ShadowShapeStyle: _ShadowedShapeStyle {
    var _erasedWithShadow: AnyShapeStyle {
        var erased = AnyShapeStyle(style)
        erased.shadow = ShadowStyle(color: color, radius: radius, x: x, y: y)
        return erased
    }
}

/// A type-erased gradient (`SwiftUI.AnyGradient`).
public struct AnyGradient: ShapeStyle, Sendable {
    public let stops: [Gradient.Stop]

    public init(gradient: Gradient) {
        self.stops = gradient.stops
    }

    public init(stops: [Gradient.Stop]) {
        self.stops = stops
    }

    public init(colors: [Color]) {
        self.stops = colors.enumerated().map { index, color in
            let location = colors.count > 1 ? Double(index) / Double(colors.count - 1) : 0.0
            return Gradient.Stop(color: color, location: location)
        }
    }
}

extension ShapeStyle where Self == AnyShapeStyle {
    /// Wraps a shape style in an `AnyShapeStyle`.
    public static func style<S: ShapeStyle>(_ style: S) -> AnyShapeStyle {
        AnyShapeStyle(style)
    }
}

extension Color {
    /// Returns a gradient representation of this color.
    public var gradient: AnyGradient {
        var faded = self
        faded.opacity = self.opacity * 0.8
        return AnyGradient(colors: [faded, self])
    }
}
