import AtomicGraph

/// A property wrapper type that can read and write a value managed by `SAGCore`.
@propertyWrapper
public struct State<Value>: DynamicProperty, _DynamicPropertyBox {
    private final class Storage: ComparedByContent {
        /// A property tells itself apart once it is in the view tree.
        var comparedContent: Any? { location }

        var location: StoredLocation<Value>?
    }

    private var _value: Value
    /// Allocated lazily on graph installation so fresh view copies share identical bytes on cold graph comparisons
    /// [O: AtomicUI/Probes, `restaurant-app`].
    private var storage: Storage?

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
            storage?.location?.get() ?? _value
        }
        nonmutating set {
            storage?.location?.set(newValue)
        }
    }

    /// A binding to the state value.
    public var projectedValue: Binding<Value> {
        Binding(StateBindingLocation(storage: storage, initialValue: _value))
    }

    private final class StateBindingLocation: BindingLocation<Value> {
        let storage: Storage?
        let initialValue: Value
        /// The value when the binding was created, so a child receiving `$state` sees `@self` change once the parent
        /// recomputes after the state changed, matching SwiftUI's `Binding` snapshot [O: AtomicUI/Probes, `changes`].
        let given: Value

        init(storage: Storage?, initialValue: Value) {
            self.storage = storage
            self.initialValue = initialValue
            self.given = storage?.location?.peek() ?? initialValue
        }

        override func get() -> Value { storage?.location?.get() ?? initialValue }
        override func set(_ value: Value) { storage?.location?.set(value) }
        override var comparedContent: Any? { (storage, given) }
    }

    private struct SignalRule: Rule {
        static var comparisonMode: ComparisonMode { .equatableAlways }
        var value: Void { () }
    }

    mutating func _detachStorage() {
        storage = nil
    }

    private func makeSignals(in subgraph: Subgraph, host: GraphHost) -> (Attribute<Void>, Attribute<UInt64>) {
        GraphHost.inScope(of: subgraph, in: host.data.graph) {
            (Attribute(SignalRule()), Attribute(value: 0 as UInt64))
        }
    }

    mutating func _makeProperty(in subgraph: Subgraph, host: GraphHost) {
        let storage = self.storage ?? Storage()
        self.storage = storage
        guard storage.location == nil else { return }
        let (signal, versionAttr) = makeSignals(in: subgraph, host: host)
        storage.location = StoredLocation(
            initialValue: _value,
            host: host,
            signal: WeakAttribute(signal),
            versionAttr: versionAttr
        )
    }

    var _remembered: (any Remembering)? { storage?.location }

    mutating func _reconnect(_ remembered: any Remembering, in subgraph: Subgraph, host: GraphHost) -> Bool {
        guard let location = remembered as? StoredLocation<Value> else { return false }
        let storage = self.storage ?? Storage()
        self.storage = storage
        let (signal, versionAttr) = makeSignals(in: subgraph, host: host)
        location.connect(host: host, signal: signal, versionAttr: versionAttr)
        storage.location = location
        return true
    }

    var _mark: Any? { storage?.location?.mark }

    mutating func _updateProperty(from cached: Any) {
        if let cachedState = cached as? State<Value> {
            storage = cachedState.storage
        }
    }
}
