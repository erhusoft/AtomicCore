import AtomicGraph

/// A property wrapper that reads a value from a view's environment (`SwiftUI.Environment` [O, DISENO-FRONTERA §1.4,
/// DISENO-C5 §3]).
@propertyWrapper public struct Environment<Value>: DynamicProperty, _EnvironmentPropertyBox {
    private final class Storage: ComparedByContent {
        /// A property tells itself apart once it is in the view tree.
        var comparedContent: Any? { valueAttr?.weakId }

        var environmentAttr: Attribute<EnvironmentValues>?
        /// Gone with the view, while an action of the program may still read the property.
        var valueAttr: WeakAttribute<Value>?
        var tracker = PropertyListTracker()
        var cachedValue: Value?
        var hasCached = false
        var thread: HostThread?
    }

    private let keyPath: KeyPath<EnvironmentValues, Value>
    private var storage = Storage()

    /// Creates an environment property to read the specified key path.
    public init(_ keyPath: KeyPath<EnvironmentValues, Value>) {
        self.keyPath = keyPath
    }

    /// The current value of the environment key path (reads from default `EnvironmentValues` when not bound to a
    /// `ViewGraph` environment attribute).
    public var wrappedValue: Value {
        guard let valueAttr = storage.valueAttr else {
            return EnvironmentValues()[keyPath: keyPath]
        }
        // The graph is used from one thread. An action of the program may run in another.
        if storage.thread?.isElsewhere == true, let value = storage.cachedValue { return value }
        if let attribute = valueAttr.attribute { return attribute.value }
        // The view is gone. What it had last stays, as in SwiftUI.
        return storage.cachedValue ?? EnvironmentValues()[keyPath: keyPath]
    }

    mutating func _makeEnvironmentProperty(environment: Attribute<EnvironmentValues>?) {
        storage.environmentAttr = environment
    }

    private struct FullEnvironmentRule: Rule {
        static var comparisonMode: ComparisonMode { .equatableAlways }
        let envAttr: Attribute<EnvironmentValues>
        let keyPath: KeyPath<EnvironmentValues, Value>
        let storage: Storage

        var value: Value {
            let env = envAttr.value.withTracker(storage.tracker)
            if !storage.hasCached || storage.tracker.hasDifferentUsedValues(env.propertyList) {
                storage.tracker.reset()
                let newValue = env.withTracker(storage.tracker)[keyPath: keyPath]
                if let oldValue = storage.cachedValue {
                    let options = ComparisonOptions(mode: .equatableAlways).union(.copyOnWrite)
                    if !compareValues(oldValue, newValue, options: options) {
                        storage.cachedValue = newValue
                    }
                } else {
                    storage.cachedValue = newValue
                }
                storage.hasCached = true
            }
            return storage.cachedValue ?? EnvironmentValues()[keyPath: keyPath]
        }
    }

    private struct KeyPathEnvironmentRule: Rule {
        static var comparisonMode: ComparisonMode { .bitwise }
        let envAttr: Attribute<EnvironmentValues>
        let keyPath: KeyPath<EnvironmentValues, Value>
        let storage: Storage

        var value: Value {
            let newValue = envAttr.value[keyPath: keyPath]
            if let oldValue = storage.cachedValue {
                let options = ComparisonOptions(mode: .equatableAlways).union(.copyOnWrite)
                if !compareValues(oldValue, newValue, options: options) {
                    storage.cachedValue = newValue
                }
            } else {
                storage.cachedValue = newValue
            }
            storage.hasCached = true
            return storage.cachedValue ?? EnvironmentValues()[keyPath: keyPath]
        }
    }

    mutating func _detachStorage() {
        storage = Storage()
    }

    mutating func _makeProperty(in subgraph: Subgraph, host: GraphHost) {
        let envAttr = storage.environmentAttr ?? host.data.environment
        storage.environmentAttr = envAttr
        storage.thread = host.thread
        guard storage.valueAttr == nil else { return }

        let keyPath = self.keyPath
        let storage = self.storage
        let derived: Attribute<Value> = GraphHost.inScope(of: subgraph, in: host.data.graph) {
            if Value.self == EnvironmentValues.self {
                return Attribute(FullEnvironmentRule(envAttr: envAttr, keyPath: keyPath, storage: storage))
            }

            // Key-path EnvironmentBox<Value> evaluates the key path directly and delegates equality
            // to compareValues(..., options: 0x103) (cold bytes, then warm Equatable) without pre-filtering
            // via PropertyListTracker. Using bitwise output comparison on `derived` preserves a cold
            // change accepted by compareValues while cutting unchanged cached values.
            return Attribute(KeyPathEnvironmentRule(envAttr: envAttr, keyPath: keyPath, storage: storage))
        }
        storage.valueAttr = WeakAttribute(derived)
    }

    /// Which values of the whole environment are read is not known until they are.
    var _mark: Any? { Value.self == EnvironmentValues.self ? nil : storage.cachedValue.map { $0 as Any } }

    mutating func _updateProperty(from cached: Any) {
        if let cachedEnv = cached as? Environment<Value> {
            storage.environmentAttr = cachedEnv.storage.environmentAttr
            storage.valueAttr = cachedEnv.storage.valueAttr
            storage.tracker = cachedEnv.storage.tracker
            storage.cachedValue = cachedEnv.storage.cachedValue
            storage.hasCached = cachedEnv.storage.hasCached
            storage.thread = cachedEnv.storage.thread
            // Key-path EnvironmentBox<Value> updates eagerly before View.body runs
            // (matching _DynamicPropertyBuffer.update -> EnvironmentBox.update in SwiftUICore 15.8.3),
            // whereas @Environment(\.self) (FullEnvironmentBox) preserves its tracked snapshot, which only changes with the
            // values that are read from it: evaluated here so that there is one once the view is gone.
            if let value = storage.valueAttr?.attribute?.value { storage.cachedValue = value }
        }
    }
}
