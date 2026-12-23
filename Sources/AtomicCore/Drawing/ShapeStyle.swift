import Foundation
import AtomicGraph

/// A shape style that can be used to paint a shape or view (`SwiftUI.ShapeStyle`).
public protocol ShapeStyle: Sendable {
    /// Associated type for the resolved concrete style.
    associatedtype Resolved: ShapeStyle = Never

    /// Resolves the style in a specific environment.
    func resolve(in environment: EnvironmentValues) -> Self.Resolved

    /// Internal hooks used by the layout/rendering engine:
    func _apply(to shape: inout _ShapeStyle_Shape)
    static func _apply(to type: inout _ShapeStyle_ShapeType)
    static func _makeView<S: Shape>(
        view: _GraphValue<_ShapeView<S, Self>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs
}

// MARK: - Default Implementations

extension ShapeStyle {
    public func resolve(in environment: EnvironmentValues) -> Never {
        fatalError("ShapeStyle.resolve(in:) cannot be called on an unresolved base style")
    }

    public func _apply(to shape: inout _ShapeStyle_Shape) {}

    public static func _apply(to type: inout _ShapeStyle_ShapeType) {}

    public static func _makeView<S: Shape>(
        view: _GraphValue<_ShapeView<S, Self>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        _ViewOutputs()
    }
}

// MARK: - General Style Modifiers

extension ShapeStyle {
    /// Modifies the shape style by multiplying its opacity with the given amount.
    @inlinable
    public func opacity(_ opacity: Double) -> some ShapeStyle {
        _OpacityShapeStyle(style: self, opacity: opacity)
    }

    /// Modifies the shape style by applying the given blend mode.
    @inlinable
    public func blendMode(_ mode: BlendMode) -> some ShapeStyle {
        _BlendModeShapeStyle(style: self, blendMode: mode)
    }

    /// Modifies the shape style by applying a shadow style.
    @inlinable
    public func shadow(_ style: ShadowStyle) -> some ShapeStyle {
        _ShadowShapeStyle(style: self, shadowStyle: style)
    }

    /// Anchors this shape style within a specific bounding rect.
    @inlinable
    public func `in`(_ rect: CGRect) -> some ShapeStyle {
        _AnchoredShapeStyle(style: self, bounds: LayoutRect(x: rect.origin.x, y: rect.origin.y, width: rect.size.width, height: rect.size.height))
    }

    /// Returns a secondary hierarchical variation of this style.
    public var secondary: some ShapeStyle {
        HierarchicalShapeStyleModifier(base: self, level: 1)
    }

    /// Returns a tertiary hierarchical variation of this style.
    public var tertiary: some ShapeStyle {
        HierarchicalShapeStyleModifier(base: self, level: 2)
    }

    /// Returns a quaternary hierarchical variation of this style.
    public var quaternary: some ShapeStyle {
        HierarchicalShapeStyleModifier(base: self, level: 3)
    }

    /// Returns a quinary hierarchical variation of this style.
    public var quinary: some ShapeStyle {
        HierarchicalShapeStyleModifier(base: self, level: 4)
    }
}

// MARK: - Never as ShapeStyle

extension Never: ShapeStyle {
    public typealias Resolved = Never

    public func resolve(in environment: EnvironmentValues) -> Never {
        fatalError("Never cannot be resolved")
    }
}

// MARK: - Standard Color ShapeStyle Shortcuts

extension ShapeStyle where Self == Color {
    public static var clear: Color { Color.clear }
    public static var black: Color { Color.black }
    public static var white: Color { Color.white }
    public static var red: Color { Color.red }
    public static var green: Color { Color.green }
    public static var blue: Color { Color.blue }
    public static var yellow: Color { Color.yellow }
    public static var orange: Color { Color.orange }
    public static var purple: Color { Color.purple }
    public static var pink: Color { Color.pink }
    public static var gray: Color { Color.gray }
    public static var mint: Color { Color.mint }
    public static var teal: Color { Color.teal }
    public static var cyan: Color { Color.cyan }
    public static var indigo: Color { Color.indigo }
    public static var brown: Color { Color.brown }
    public static var accentColor: Color { Color.accentColor }
}

// MARK: - Semantic styles

extension ShapeStyle where Self == ForegroundStyle {
    /// The foreground style of the environment (`SwiftUI.ShapeStyle.foreground`).
    public static var foreground: ForegroundStyle { ForegroundStyle() }
}

extension ShapeStyle where Self == BackgroundStyle {
    /// The background style of the environment (`SwiftUI.ShapeStyle.background`).
    public static var background: BackgroundStyle { BackgroundStyle() }
}

/// The color of a link (`SwiftUI.LinkShapeStyle`).
public struct LinkShapeStyle: ShapeStyle, _ErasableShapeStyle, Sendable {
    public init() {}
    public var _erased: AnyShapeStyle { AnyShapeStyle(Color.link) }
}

/// The color of the text a field shows while it is empty (`SwiftUI.PlaceholderTextShapeStyle`).
public struct PlaceholderTextShapeStyle: ShapeStyle, _ErasableShapeStyle, Sendable {
    public init() {}
    public var _erased: AnyShapeStyle { AnyShapeStyle(Color.placeholder) }
}

/// The color behind what is selected (`SwiftUI.SelectionShapeStyle`).
public struct SelectionShapeStyle: ShapeStyle, _ErasableShapeStyle, Sendable {
    public init() {}
    public var _erased: AnyShapeStyle { AnyShapeStyle(Color.selection) }
}

/// The color of a window (`SwiftUI.WindowBackgroundShapeStyle`).
public struct WindowBackgroundShapeStyle: ShapeStyle, _ErasableShapeStyle, Sendable {
    public init() {}
    public var _erased: AnyShapeStyle { ._windowBackground }
}

/// The filling of a shape that stands out little (`SwiftUI.FillShapeStyle`).
public struct FillShapeStyle: ShapeStyle, _ErasableShapeStyle, Sendable {
    public init() {}
    public var _erased: AnyShapeStyle { ._fill }
}

extension ShapeStyle where Self == LinkShapeStyle {
    /// The color of a link.
    public static var link: LinkShapeStyle { LinkShapeStyle() }
}

extension ShapeStyle where Self == PlaceholderTextShapeStyle {
    /// The color of the text a field shows while it is empty.
    public static var placeholder: PlaceholderTextShapeStyle { PlaceholderTextShapeStyle() }
}

extension ShapeStyle where Self == SelectionShapeStyle {
    /// The color behind what is selected.
    public static var selection: SelectionShapeStyle { SelectionShapeStyle() }
}

extension ShapeStyle where Self == WindowBackgroundShapeStyle {
    /// The color of a window.
    public static var windowBackground: WindowBackgroundShapeStyle { WindowBackgroundShapeStyle() }
}

extension ShapeStyle where Self == FillShapeStyle {
    /// The filling of a shape that stands out little.
    public static var fill: FillShapeStyle { FillShapeStyle() }
}

// MARK: - Gradients and images

extension ShapeStyle where Self == LinearGradient {
    /// A gradient along a line.
    public static func linearGradient(_ gradient: Gradient, startPoint: UnitPoint, endPoint: UnitPoint) -> LinearGradient {
        LinearGradient(gradient: gradient, startPoint: startPoint, endPoint: endPoint)
    }

    /// A gradient along a line.
    public static func linearGradient(colors: [Color], startPoint: UnitPoint, endPoint: UnitPoint) -> LinearGradient {
        LinearGradient(gradient: Gradient(colors: colors), startPoint: startPoint, endPoint: endPoint)
    }

    /// A gradient along a line.
    public static func linearGradient(stops: [Gradient.Stop], startPoint: UnitPoint, endPoint: UnitPoint) -> LinearGradient {
        LinearGradient(gradient: Gradient(stops: stops), startPoint: startPoint, endPoint: endPoint)
    }
}

extension ShapeStyle where Self == RadialGradient {
    /// A gradient in circles.
    public static func radialGradient(_ gradient: Gradient, center: UnitPoint, startRadius: Double, endRadius: Double) -> RadialGradient {
        RadialGradient(gradient: gradient, center: center, startRadius: startRadius, endRadius: endRadius)
    }

    /// A gradient in circles.
    public static func radialGradient(colors: [Color], center: UnitPoint, startRadius: Double, endRadius: Double) -> RadialGradient {
        RadialGradient(gradient: Gradient(colors: colors), center: center, startRadius: startRadius, endRadius: endRadius)
    }

    /// A gradient in circles.
    public static func radialGradient(stops: [Gradient.Stop], center: UnitPoint, startRadius: Double, endRadius: Double) -> RadialGradient {
        RadialGradient(gradient: Gradient(stops: stops), center: center, startRadius: startRadius, endRadius: endRadius)
    }
}

extension ShapeStyle where Self == EllipticalGradient {
    /// A gradient in ellipses.
    public static func ellipticalGradient(_ gradient: Gradient, center: UnitPoint = .center, startRadiusFraction: Double = 0, endRadiusFraction: Double = 0.5) -> EllipticalGradient {
        EllipticalGradient(gradient: gradient, center: center, startRadiusFraction: startRadiusFraction, endRadiusFraction: endRadiusFraction)
    }

    /// A gradient in ellipses.
    public static func ellipticalGradient(colors: [Color], center: UnitPoint = .center, startRadiusFraction: Double = 0, endRadiusFraction: Double = 0.5) -> EllipticalGradient {
        EllipticalGradient(gradient: Gradient(colors: colors), center: center, startRadiusFraction: startRadiusFraction, endRadiusFraction: endRadiusFraction)
    }

    /// A gradient in ellipses.
    public static func ellipticalGradient(stops: [Gradient.Stop], center: UnitPoint = .center, startRadiusFraction: Double = 0, endRadiusFraction: Double = 0.5) -> EllipticalGradient {
        EllipticalGradient(gradient: Gradient(stops: stops), center: center, startRadiusFraction: startRadiusFraction, endRadiusFraction: endRadiusFraction)
    }
}

extension ShapeStyle where Self == AngularGradient {
    /// A gradient that turns around a point.
    public static func angularGradient(_ gradient: Gradient, center: UnitPoint, startAngle: Angle, endAngle: Angle) -> AngularGradient {
        AngularGradient(gradient: gradient, center: center, startAngle: startAngle, endAngle: endAngle)
    }

    /// A gradient that turns around a point.
    public static func angularGradient(colors: [Color], center: UnitPoint, startAngle: Angle, endAngle: Angle) -> AngularGradient {
        AngularGradient(gradient: Gradient(colors: colors), center: center, startAngle: startAngle, endAngle: endAngle)
    }

    /// A gradient that turns around a point.
    public static func angularGradient(stops: [Gradient.Stop], center: UnitPoint, startAngle: Angle, endAngle: Angle) -> AngularGradient {
        AngularGradient(gradient: Gradient(stops: stops), center: center, startAngle: startAngle, endAngle: endAngle)
    }
}

extension ShapeStyle where Self == AngularGradient {
    /// A gradient that turns a whole turn around a point.
    public static func conicGradient(_ gradient: Gradient, center: UnitPoint, angle: Angle = .zero) -> AngularGradient {
        AngularGradient(gradient: gradient, center: center, angle: angle)
    }

    /// A gradient that turns a whole turn around a point.
    public static func conicGradient(colors: [Color], center: UnitPoint, angle: Angle = .zero) -> AngularGradient {
        AngularGradient(gradient: Gradient(colors: colors), center: center, angle: angle)
    }

    /// A gradient that turns a whole turn around a point.
    public static func conicGradient(stops: [Gradient.Stop], center: UnitPoint, angle: Angle = .zero) -> AngularGradient {
        AngularGradient(gradient: Gradient(stops: stops), center: center, angle: angle)
    }
}

extension AnyGradient {
    /// The colors with how those between them are found.
    var plain: Gradient {
        var gradient = Gradient(stops: stops)
        gradient.space = colorSpace
        return gradient
    }
}

extension ShapeStyle where Self == LinearGradient {
    /// A gradient along a line.
    public static func linearGradient(_ gradient: AnyGradient, startPoint: UnitPoint, endPoint: UnitPoint) -> some ShapeStyle {
        LinearGradient(gradient: gradient.plain, startPoint: startPoint, endPoint: endPoint)
    }
}

extension ShapeStyle where Self == RadialGradient {
    /// A gradient in circles.
    public static func radialGradient(_ gradient: AnyGradient, center: UnitPoint = .center, startRadius: Double = 0, endRadius: Double) -> some ShapeStyle {
        RadialGradient(gradient: gradient.plain, center: center, startRadius: startRadius, endRadius: endRadius)
    }
}

extension ShapeStyle where Self == EllipticalGradient {
    /// A gradient in ellipses.
    public static func ellipticalGradient(_ gradient: AnyGradient, center: UnitPoint = .center, startRadiusFraction: Double = 0, endRadiusFraction: Double = 0.5) -> some ShapeStyle {
        EllipticalGradient(gradient: gradient.plain, center: center, startRadiusFraction: startRadiusFraction, endRadiusFraction: endRadiusFraction)
    }
}

extension ShapeStyle where Self == AngularGradient {
    /// A gradient that turns around a point.
    public static func angularGradient(_ gradient: AnyGradient, center: UnitPoint = .center, startAngle: Angle, endAngle: Angle) -> some ShapeStyle {
        AngularGradient(gradient: gradient.plain, center: center, startAngle: startAngle, endAngle: endAngle)
    }

    /// A gradient that turns a whole turn around a point.
    public static func conicGradient(_ gradient: AnyGradient, center: UnitPoint = .center, angle: Angle = .zero) -> some ShapeStyle {
        AngularGradient(gradient: gradient.plain, center: center, angle: angle)
    }
}

extension ShapeStyle where Self == ImagePaint {
    /// Fills with `image`, over and over.
    public static func image(
        _ image: Image, sourceRect: LayoutRect = LayoutRect(x: 0, y: 0, width: 1, height: 1), scale: Double = 1
    ) -> ImagePaint {
        ImagePaint(image: image, sourceRect: sourceRect, scale: scale)
    }
}
