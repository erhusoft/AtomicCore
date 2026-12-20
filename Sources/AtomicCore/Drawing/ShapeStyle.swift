import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(AtomicGraphics)
import AtomicGraphics
#endif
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
    public static var accentColor: Color { Color.accentColor }
}
