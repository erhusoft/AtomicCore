import AtomicGraph

/// A property wrapper type that can read and write a value managed by `SAGCore`.
@propertyWrapper
public struct State<Value>: DynamicProperty, _DynamicPropertyBox {
    private final class Storage {
        var location: StoredLocation<Value>?
    }

    private var _value: Value
    private var storage = Storage()

    /// Creates a state property that stores an initial value (`SwiftUI.State.init(initialValue:)`).
    public init(initialValue value: Value) {
        self.init(wrappedValue: value)
    }

    /// Creates a state property that stores an initial wrapped value.
    public init(wrappedValue value: Value) {
        self._value = value
    }

    /// The underlying value referenced by the state variable.
    public var wrappedValue: Value {
        get {
            storage.location?.get() ?? _value
        }
        nonmutating set {
            storage.location?.set(newValue)
        }
    }

    /// A binding to the state value.
    public var projectedValue: Binding<Value> {
        let storage = self.storage
        let fallback = self._value
        return Binding(
            get: { storage.location?.get() ?? fallback },
            set: { storage.location?.set($0) }
        )
    }

    private struct SignalRule: Rule {
        static var comparisonMode: ComparisonMode { .equatableAlways }
        var value: Void { () }
    }

    mutating func _detachStorage() {
        storage = Storage()
    }

    mutating func _makeProperty(in subgraph: Subgraph, host: GraphHost) {
        guard storage.location == nil else { return }
        let (signal, versionAttr): (Attribute<Void>, Attribute<UInt64>) = GraphHost.inScope(of: subgraph, in: host.data.graph) {
            (Attribute(SignalRule()), Attribute(value: 0 as UInt64))
        }
        storage.location = StoredLocation(
            initialValue: _value,
            host: host,
            signal: WeakAttribute(signal),
            versionAttr: versionAttr
        )
    }

    mutating func _updateProperty(from cached: Any) {
        if let cachedState = cached as? State<Value> {
            storage.location = cachedState.storage.location
        }
    }
}
