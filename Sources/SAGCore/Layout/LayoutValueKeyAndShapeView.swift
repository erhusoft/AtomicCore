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

// MARK: - KeyframeTrackContent & Keyframes Protocols

/// A container holding resolved keyframe track descriptors.
public struct _ResolvedKeyframeTrackContent<Value: Animatable>: Sendable {
    public init() {}
}

/// Protocol representing content in an individual keyframe track.
public protocol KeyframeTrackContent<Value> {
    associatedtype Value: Animatable = Self.Body.Value
    associatedtype Body: KeyframeTrackContent

    @KeyframeTrackContentBuilder<Self.Value> var body: Self.Body { get }
    func _resolve(into resolved: inout _ResolvedKeyframeTrackContent<Self.Value>)
}

extension KeyframeTrackContent where Self.Value == Self.Body.Value {
    public func _resolve(into resolved: inout _ResolvedKeyframeTrackContent<Self.Value>) {
        body._resolve(into: &resolved)
    }
}

/// A container holding resolved multi-track keyframe definitions.
public struct _ResolvedKeyframes<Value>: @unchecked Sendable {
    public init() {}
}

/// Protocol defining a multi-track sequence of keyframe animations.
public protocol Keyframes<Value> {
    associatedtype Value = Double
    associatedtype Body: Keyframes

    @KeyframesBuilder<Self.Value> var body: Self.Body { get }
    func _resolve(into resolved: inout _ResolvedKeyframes<Self.Value>, initialValue: Self.Value, initialVelocity: Self.Value?)
}

extension Keyframes {
    public func _resolve(into resolved: inout _ResolvedKeyframes<Self.Value>, initialValue: Self.Value, initialVelocity: Self.Value?) {
        // Default recursive or leaf resolution hook
    }
}

/// A placeholder keyframe sequence representing an empty or terminal sequence.
public struct EmptyKeyframes<Value>: Keyframes {
    public typealias Body = EmptyKeyframes<Value>

    public init() {}

    public var body: EmptyKeyframes<Value> {
        EmptyKeyframes<Value>()
    }

    public func _resolve(into resolved: inout _ResolvedKeyframes<Value>, initialValue: Value, initialVelocity: Value?) {}
}

/// A result builder for constructing keyframe track content.
@resultBuilder
public struct KeyframeTrackContentBuilder<Value: Animatable> {
    public static func buildBlock() -> [Any] {
        []
    }

    public static func buildBlock<K>(_ components: K...) -> [K] {
        components
    }

    public static func buildOptional<K>(_ component: [K]?) -> [K] {
        component ?? []
    }

    public static func buildEither<K>(first component: [K]) -> [K] {
        component
    }

    public static func buildEither<K>(second component: [K]) -> [K] {
        component
    }
}
