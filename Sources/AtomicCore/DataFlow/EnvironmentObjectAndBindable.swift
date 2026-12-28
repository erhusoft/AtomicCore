import AtomicGraph
import Foundation

/// A property wrapper that reads an observable object supplied by a parent or ancestor view (`SwiftUI.EnvironmentObject`).
@propertyWrapper
public struct EnvironmentObject<ObjectType: AnyObject>: DynamicProperty, _EnvironmentPropertyBox {
    private final class Storage: ComparedByContent {
        /// A property tells itself apart once it is in the view tree.
        var comparedContent: Any? { watch }

        var environment: Attribute<EnvironmentValues>?
        /// Gone with the view, while an action of the program may still read the property.
        var object: WeakAttribute<Reference>?
        /// The object the view had last.
        var last: ObjectType?
        var watch: ObjectWatch?

        var current: ObjectType? {
            guard let object else { return environment?.value.environmentObject(for: ObjectType.self) }
            guard let attribute = object.attribute else { return last }
            last = attribute.value.object
            return last
        }
    }

    private struct Reference: Equatable {
        let object: ObjectType?

        static func == (one: Reference, other: Reference) -> Bool { one.object === other.object }
    }

    /// Only another object matters to who reads it, not the rest of the environment.
    private struct ObjectRule: Rule {
        static var comparisonMode: ComparisonMode { .equatableAlways }
        let environment: Attribute<EnvironmentValues>

        var value: Reference { Reference(object: environment.value.environmentObject(for: ObjectType.self)) }
    }

    /// Allocated lazily on graph installation so fresh view copies share identical bytes on cold graph comparisons
    /// [O: AtomicUI/Probes, `restaurant-app`].
    private var storage: Storage?

    public init() {}

    public var wrappedValue: ObjectType {
        guard let object = storage?.current else {
            fatalError("No ObservableObject of type \(ObjectType.self) found in environment. A View.environmentObject(_:) modifier is missing on an ancestor.")
        }
        storage?.watch?.read(object)
        return object
    }

    public var projectedValue: ObjectBindings<ObjectType> {
        ObjectBindings(object: wrappedValue)
    }

    mutating func _makeEnvironmentProperty(environment: Attribute<EnvironmentValues>?) {
        let storage = self.storage ?? Storage()
        self.storage = storage
        storage.environment = environment
    }

    mutating func _detachStorage() {
        storage = nil
    }

    mutating func _makeProperty(in subgraph: Subgraph, host: GraphHost) {
        let storage = self.storage ?? Storage()
        self.storage = storage
        if storage.watch == nil {
            storage.watch = ObjectWatch(in: subgraph, host: host)
        }
        if storage.object == nil, let environment = storage.environment {
            storage.object = GraphHost.inScope(of: subgraph, in: host.data.graph) {
                WeakAttribute(Attribute(ObjectRule(environment: environment)))
            }
        }
    }

    var _mark: Any? { storage?.watch?.mark }

    mutating func _updateProperty(from cached: Any) {
        if let cached = cached as? EnvironmentObject<ObjectType> {
            storage = cached.storage
            if let object = storage?.current { storage?.watch?.read(object) }
        }
    }
}

/// A property wrapper that supports creating bindings to mutable properties of an observable object (`SwiftUI.Bindable`).
@dynamicMemberLookup
@propertyWrapper
public struct Bindable<Value: AnyObject>: @unchecked Sendable {
    public var wrappedValue: Value

    public init(wrappedValue: Value) {
        self.wrappedValue = wrappedValue
    }

    public init(_ wrappedValue: Value) {
        self.wrappedValue = wrappedValue
    }

    public var projectedValue: Bindable<Value> {
        self
    }

    public subscript<Subject>(dynamicMember keyPath: ReferenceWritableKeyPath<Value, Subject>) -> Binding<Subject> {
        Binding(makeObjectBindingLocation(wrappedValue, keyPath))
    }
}

/// A container for values passed from child views to custom containers (`SwiftUI.ContainerValues`).
public struct ContainerValues: @unchecked Sendable {
    private var values: [ObjectIdentifier: Any] = [:]
    /// The tags of the view, one for each type.
    private var tags: [ObjectIdentifier: Any] = [:]

    public init() {}

    /// The tag of that type that the view was given with `tag(_:)`, or that its `ForEach` gives it
    /// (`SwiftUI.ContainerValues.tag(for:)`).
    public func tag<V: Hashable>(for type: V.Type) -> V? {
        tags[ObjectIdentifier(type)] as? V
    }

    /// Whether the view has that tag (`SwiftUI.ContainerValues.hasTag(_:)`).
    public func hasTag<V: Hashable>(_ tag: V) -> Bool {
        self.tag(for: V.self) == tag
    }

    /// Notes a tag. One set further in is written later, and stays.
    mutating func setTag<V: Hashable>(_ tag: V, includeOptional: Bool) {
        tags[ObjectIdentifier(V.self)] = tag
        if includeOptional { tags[ObjectIdentifier(V?.self)] = Optional(tag) as Any }
    }

    public subscript<K: ContainerValueKey>(key: K.Type) -> K.Value {
        get {
            // Looked for before the type, as "none" is also a value of an optional.
            guard let value = values[ObjectIdentifier(key)] else { return K.defaultValue }
            return value as? K.Value ?? K.defaultValue
        }
        set {
            values[ObjectIdentifier(key)] = newValue
        }
    }

    /// These values, and those of `other` that these do not set.
    func merging(_ other: ContainerValues) -> ContainerValues {
        var result = self
        result.values.merge(other.values) { own, _ in own }
        result.tags.merge(other.tags) { own, _ in own }
        return result
    }
}

/// A key for custom container values.
public protocol ContainerValueKey {
    associatedtype Value
    static var defaultValue: Value { get }
}

/// Where the environment keeps the object of one type.
private struct EnvironmentObjectKey<Object: AnyObject>: EnvironmentKey {
    static var defaultValue: EnvironmentObjectBox { EnvironmentObjectBox() }
}

private struct EnvironmentObjectBox: @unchecked Sendable {
    var object: AnyObject?
}

/// Names a type in a key path.
private struct ObjectType<Object: AnyObject>: Hashable {}

extension EnvironmentValues {
    private subscript<Object: AnyObject>(object _: ObjectType<Object>) -> EnvironmentObjectBox {
        get { self[EnvironmentObjectKey<Object>.self] }
        set { self[EnvironmentObjectKey<Object>.self] = newValue }
    }

    func environmentObject<T: AnyObject>(for type: T.Type) -> T? {
        self[object: ObjectType<T>()].object as? T
    }

    /// Gives an object to the views that read this environment, under its type.
    @_spi(Host) public mutating func _setObject<T: AnyObject>(_ object: T?) {
        self[object: ObjectType<T>()] = EnvironmentObjectBox(object: object)
    }

    fileprivate subscript<T: AnyObject>(required type: ObjectType<T>) -> T {
        guard let object = self[object: type].object as? T else {
            fatalError("No object of type \(T.self) found in environment. A View.environment(_:) modifier is missing on an ancestor.")
        }
        return object
    }

    fileprivate subscript<T: AnyObject>(optional type: ObjectType<T>) -> T? {
        self[object: type].object as? T
    }

    fileprivate static func objectPath<T: AnyObject>(_ type: T.Type) -> WritableKeyPath<EnvironmentValues, EnvironmentObjectBox> {
        \EnvironmentValues[object: ObjectType<T>()]
    }
}

extension Environment {
    /// Reads the object of this type that an ancestor supplied with `environment(_:)`.
    public init(_ objectType: Value.Type) where Value: AnyObject {
        self.init(\EnvironmentValues[required: ObjectType<Value>()])
    }

    /// Reads the object of this type, or `nil` when no ancestor supplied one.
    public init<Object: AnyObject>(_ objectType: Object.Type) where Value == Object? {
        self.init(\EnvironmentValues[optional: ObjectType<Object>()])
    }
}

nonisolated extension View {
    /// Supplies an `@Observable` object to this view and its descendants.
    public func environment<T: AnyObject>(_ object: T?) -> some View {
        modifier(_EnvironmentKeyWritingModifier(
            keyPath: EnvironmentValues.objectPath(T.self), value: EnvironmentObjectBox(object: object)))
    }

    /// Supplies an observable object to this view and its descendants.
    public func environmentObject<T: AnyObject>(_ object: T) -> some View {
        modifier(_EnvironmentKeyWritingModifier(
            keyPath: EnvironmentValues.objectPath(T.self), value: EnvironmentObjectBox(object: object)))
    }
}
