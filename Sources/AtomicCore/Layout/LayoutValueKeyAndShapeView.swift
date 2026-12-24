import AtomicGraph
import Foundation

// MARK: - LayoutValueKey

/// A key for defining custom layout values and traits attached to views.
public protocol LayoutValueKey {
    /// The value type stored by this layout key.
    associatedtype Value

    /// The default value for this key when none is specified.
    static var defaultValue: Self.Value { get }
}

/// Type-erased or internal representation of layout values stored per view.
public struct LayoutValues: @unchecked Sendable {
    private var storage: [ObjectIdentifier: Any] = [:]

    public init() {}

    public subscript<K: LayoutValueKey>(key: K.Type) -> K.Value {
        get {
            storage[ObjectIdentifier(key)] as? K.Value ?? K.defaultValue
        }
        set {
            storage[ObjectIdentifier(key)] = newValue
        }
    }

    var isEmpty: Bool { storage.isEmpty }

    /// Adds the values of `other` that these values do not set.
    mutating func merge(_ other: LayoutValues) {
        storage.merge(other.storage) { own, _ in own }
    }
}

/// A view modifier that attaches a layout value to a view.
public struct _LayoutValueModifier<K: LayoutValueKey>: _RemoveGlobalActorIsolation, ViewModifier, Equatable, @unchecked Sendable where K.Value: Equatable {
    public var value: K.Value

    public init(value: K.Value) {
        self.value = value
    }

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_LayoutValueModifier<K>>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, in: inputs) { child in
            let node = child.redrawing { child.items(in: $0) }
            node.layoutValues = child.layoutValues
            node.layoutValues[K.self] = value.value.value
            return node
        }
        return outputs
    }

    public static func == (lhs: _LayoutValueModifier<K>, rhs: _LayoutValueModifier<K>) -> Bool {
        lhs.value == rhs.value
    }
}

nonisolated extension View {
    /// Associates a custom layout value with this view for parent layout containers to read.
    public func layoutValue<K: LayoutValueKey>(key: K.Type, value: K.Value) -> some View where K.Value: Equatable {
        modifier(_LayoutValueModifier<K>(value: value))
    }
}

// MARK: - ShapeView

/// A view that represents and renders an underlying geometric shape.
public protocol ShapeView<Content>: View {
    /// The geometric shape type.
    associatedtype Content: Shape

    /// The geometric shape rendered by this view.
    var shape: Self.Content { get }
}

extension _ShapeView: ShapeView {}
extension StrokeShapeView: ShapeView {}
extension StrokeBorderShapeView: ShapeView {}
extension FillShapeView: ShapeView {}

nonisolated extension ShapeView {
    /// Fills the shape over what this view draws (`SwiftUI.ShapeView.fill(_:style:)`).
    nonisolated public func fill<S: ShapeStyle>(_ content: S = .foreground, style: FillStyle = FillStyle())
        -> FillShapeView<Content, S, Self> {
        FillShapeView(shape: shape, style: content, fillStyle: style, background: self)
    }

    /// Draws a line along the shape over what this view draws (`SwiftUI.ShapeView.stroke(_:style:antialiased:)`).
    nonisolated public func stroke<S: ShapeStyle>(_ content: S, style: StrokeStyle, antialiased: Bool = true)
        -> StrokeShapeView<Content, S, Self> {
        StrokeShapeView(shape: shape, style: content, strokeStyle: style, isAntialiased: antialiased, background: self)
    }

    nonisolated public func stroke<S: ShapeStyle>(_ content: S, lineWidth: Double = 1, antialiased: Bool = true)
        -> StrokeShapeView<Content, S, Self> {
        stroke(content, style: StrokeStyle(lineWidth: lineWidth), antialiased: antialiased)
    }
}

nonisolated extension ShapeView where Content: InsettableShape {
    /// Draws a line inside the edge of the shape over what this view draws
    /// (`SwiftUI.ShapeView.strokeBorder(_:style:antialiased:)`).
    nonisolated public func strokeBorder<S: ShapeStyle>(_ content: S = .foreground, style: StrokeStyle, antialiased: Bool = true)
        -> StrokeBorderShapeView<Content, S, Self> {
        StrokeBorderShapeView(shape: shape, style: content, strokeStyle: style, isAntialiased: antialiased, background: self)
    }

    nonisolated public func strokeBorder<S: ShapeStyle>(_ content: S = .foreground, lineWidth: Double = 1,
                                                        antialiased: Bool = true) -> StrokeBorderShapeView<Content, S, Self> {
        strokeBorder(content, style: StrokeStyle(lineWidth: lineWidth), antialiased: antialiased)
    }
}

