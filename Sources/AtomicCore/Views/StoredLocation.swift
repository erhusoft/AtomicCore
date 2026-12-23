import AtomicGraph

/// Graph-backed mutable storage for `@State` values.
public final class StoredLocation<Value> {
    private var _value: Value
    /// For each write that is waiting for its transaction, what there was before it. What is computed meanwhile sees the
    /// first of them, so that every transaction goes from what the one before left.
    private var before: [Value] = []
    private weak var host: GraphHost?
    private var signal: WeakAttribute<Void>
    /// Weak, like `signal`: once the view's subgraph is destroyed, a write that is still on its way changes nothing.
    private var versionAttr: WeakAttribute<UInt64>?
    private var version: UInt64 = 0
    /// Another one each time that a new value is taken in, once a computation has read it.
    private(set) var mark: UInt64 = 0
    private var wasRead = false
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
        before = []
    }

    /// Reads the current value, registering a dependency on `signal` when inside a graph evaluation, which sees the
    /// value of the transaction it is for.
    public func get() -> Value {
        if host != nil {
            if let attr = signal.attribute {
                _ = attr.value
            }
            if let attr = versionAttr?.attribute {
                _ = attr.value
            }
            if !wasRead || !before.isEmpty, Graph.isUpdating {
                wasRead = true
                if let waiting = before.first { return waiting }
            }
        }
        return _value
    }

    /// Stores the value, so that it is read back at once, and enqueues in `host.asyncTransaction` the invalidation of
    /// what depends on it, without calling `setNeedsUpdate`.
    public func set(_ newValue: Value) {
        set(newValue, isAboutToHappen: false)
    }

    /// The same. `isAboutToHappen` says that it stands for something that is just about to change, which is read from
    /// where it is: what was changed before in another transaction is taken in now, while it can be seen.
    func set(_ newValue: Value, isAboutToHappen: Bool) {
        guard let host else {
            _value = newValue
            return
        }
        let options = ComparisonOptions(mode: .equatableAlways).union(.copyOnWrite)
        guard !compareValues(_value, newValue, options: options) else { return }
        if first == nil { first = .some(_value) }
        before.append(_value)
        _value = newValue
        host.enqueueWrite(StoredLocationWrite(location: self), isAboutToHappen: isAboutToHappen)
    }

    fileprivate func publishWrite() {
        if !before.isEmpty { before.removeFirst() }
        version &+= 1
        if wasRead { mark = version }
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
