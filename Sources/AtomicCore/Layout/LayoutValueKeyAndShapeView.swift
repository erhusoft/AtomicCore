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
}

/// A view modifier that attaches a layout value to a view.
public struct _LayoutValueModifier<K: LayoutValueKey>: ViewModifier, Equatable, @unchecked Sendable where K.Value: Equatable {
    public var value: K.Value

    public init(value: K.Value) {
        self.value = value
    }

    public func body(content: Content) -> some View {
        content
    }

    public static func == (lhs: _LayoutValueModifier<K>, rhs: _LayoutValueModifier<K>) -> Bool {
        lhs.value == rhs.value
    }
}

extension View {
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

