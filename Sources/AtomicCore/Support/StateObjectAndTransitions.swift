import AtomicGraph
import Foundation

// MARK: - StateObject

/// A property wrapper type that instantiates an observable model object (`SwiftUI.StateObject`).
@propertyWrapper
public struct StateObject<ObjectType: AnyObject>: DynamicProperty, _DynamicPropertyBox {
    /// What lives as long as the view does: the object and the watch on it.
    private final class Held: Remembering {
        var value: ObjectType?
        var watch: ObjectWatch?

        var remembersSomething: Bool { value != nil }

        func leaveRow() { watch = nil }
    }

    private final class Storage: ComparedByContent, @unchecked Sendable {
        /// A property tells itself apart once it is in the view tree. Before, `thunk` would make another object, and as in
        /// SwiftUI of macOS 15.8.3 it is not the same as the one before it, so the body of its view runs again
        /// [O: AtomicUI/Probes, `objects`].
        var comparedContent: Any? { held.watch == nil ? self : held }

        var held = Held()
        let thunk: () -> ObjectType

        init(thunk: @escaping () -> ObjectType) {
            self.thunk = thunk
        }

        func get() -> ObjectType {
            if let value = held.value {
                return value
            }
            let initial = thunk()
            held.value = initial
            return initial
        }
    }

    private var storage: Storage

    public init(wrappedValue thunk: @autoclosure @escaping () -> ObjectType) {
        self.storage = Storage(thunk: thunk)
    }

    public var wrappedValue: ObjectType {
        let value = storage.get()
        storage.held.watch?.read(value)
        return value
    }

    public var projectedValue: ObjectBindings<ObjectType> {
        ObjectBindings(object: wrappedValue)
    }

    mutating func _detachStorage() {
        storage = Storage(thunk: storage.thunk)
    }

    mutating func _makeProperty(in subgraph: Subgraph, host: GraphHost) {
        if storage.held.watch == nil {
            storage.held.watch = ObjectWatch(in: subgraph, host: host)
        }
    }

    var _remembered: (any Remembering)? { storage.held }

    mutating func _reconnect(_ remembered: any Remembering, in subgraph: Subgraph, host: GraphHost) -> Bool {
        guard let held = remembered as? Held else { return false }
        held.watch = ObjectWatch(in: subgraph, host: host)
        storage.held = held
        return true
    }

    var _mark: Any? { storage.held.watch?.mark }

    mutating func _updateProperty(from cached: Any) {
        if let cached = cached as? StateObject<ObjectType> {
            storage.held = cached.storage.held
            storage.held.watch?.read(storage.get())
        }
    }
}

// MARK: - SlideTransition

/// An asymmetric transition that slides views in and out from an edge (`SwiftUI.SlideTransition`).
public struct SlideTransition: Equatable, Sendable {
    public var edge: Edge

    public init(edge: Edge = .leading) {
        self.edge = edge
    }
}

// MARK: - PreferredColorSchemeKey

/// The color scheme views ask of the presentation they are in, such as their window (`SwiftUI.PreferredColorSchemeKey`).
/// The first view to ask for one, in the order the views are drawn, has it.
public struct PreferredColorSchemeKey: PreferenceKey {
    public typealias Value = ColorScheme?

    public static var defaultValue: ColorScheme? { nil }

    public static func reduce(value: inout ColorScheme?, nextValue: () -> ColorScheme?) {
        if value == nil { value = nextValue() }
    }
}

// MARK: - HierarchicalShapeStyleModifier

/// A shape style modifier that applies a hierarchical level (`SwiftUI.HierarchicalShapeStyleModifier`).
@frozen
public struct HierarchicalShapeStyleModifier<Base: ShapeStyle>: ShapeStyle, Sendable where Base: Sendable {
    public var base: Base
    public var level: Int

    public init(base: Base, level: Int) {
        self.base = base
        self.level = level
    }

    public typealias Resolved = Never

    public func _apply(to shape: inout _ShapeStyle_Shape) {}
    public static func _apply(to type: inout _ShapeStyle_ShapeType) {}
}

extension HierarchicalShapeStyleModifier: Equatable where Base: Equatable {}
