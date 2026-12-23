import AtomicGraph

/// Graph-backed mutable storage for `@State` values.
public final class StoredLocation<Value> {
    private var _value: Value
    private weak var host: GraphHost?
    private var signal: WeakAttribute<Void>
    /// Weak, like `signal`: once the view's subgraph is destroyed, a write that is still on its way changes nothing.
    private var versionAttr: WeakAttribute<UInt64>?
    private var version: UInt64 = 0
    /// The value there was at first, once there is another one.
    private var first: Value?

    /// Creates a stored location bound to an optional `GraphHost` and a weak signal attribute.
    @_spi(Host) public convenience init(initialValue: Value, host: GraphHost?, signal: WeakAttribute<Void>) {
        self.init(initialValue: initialValue, host: host, signal: signal, versionAttr: nil)
    }

    init(
        initialValue: Value,
        host: GraphHost?,
        signal: WeakAttribute<Void>,
        versionAttr: Attribute<UInt64>?
    ) {
        self._value = initialValue
        self.host = host
        self.signal = signal
        self.versionAttr = versionAttr.map { WeakAttribute($0) }
    }

    /// Connects the value, with what it is now, to a view that takes the place of the one that had it.
    func connect(host: GraphHost, signal: Attribute<Void>, versionAttr: Attribute<UInt64>) {
        self.host = host
        self.signal = WeakAttribute(signal)
        self.versionAttr = WeakAttribute(versionAttr)
    }

    /// Reads the current value, registering a dependency on `signal` when inside a graph evaluation.
    public func get() -> Value {
        if host != nil {
            if let attr = signal.attribute {
                _ = attr.value
            }
            if let attr = versionAttr?.attribute {
                _ = attr.value
            }
        }
        return _value
    }

    /// Stores the value, so that it is read back at once, and enqueues in `host.asyncTransaction` the invalidation of
    /// what depends on it, without calling `setNeedsUpdate`.
    public func set(_ newValue: Value) {
        guard let host else {
            _value = newValue
            return
        }
        let options = ComparisonOptions(mode: .equatableAlways).union(.copyOnWrite)
        guard !compareValues(_value, newValue, options: options) else { return }
        if first == nil { first = .some(_value) }
        _value = newValue
        host.asyncTransaction(_currentTransaction, mutation: StoredLocationWrite(location: self))
    }

    fileprivate func publishWrite() {
        version &+= 1
        if let attr = versionAttr?.attribute {
            attr.value = version
        }
        signal.attribute?.invalidateValue()
    }
}

extension StoredLocation: Remembering {
    /// Whether there is something else than what there was at first.
    var remembersSomething: Bool {
        let options = ComparisonOptions(mode: .equatableAlways).union(.copyOnWrite)
        if let first, !compareValues(first, _value, options: options) { return true }
        return !_isPOD(Value.self) && holdsObject(_value)
    }
}

private struct StoredLocationWrite<Value>: GraphMutation {
    weak var location: StoredLocation<Value>?

    func apply(to host: GraphHost) {
        location?.publishWrite()
    }
}
