import AtomicGraph

/// Graph-backed mutable storage for `@State` values.
public final class StoredLocation<Value> {
    private var _value: Value
    /// For each write that is waiting for its transaction, what there was before it. What is computed meanwhile sees the
    /// first of them, so that every transaction goes from what the one before left.
    private var before: [Value] = []
    /// What other threads wrote, each in its transaction, until the thread of the host takes it in.
    private var fromElsewhere: [(value: Value, transaction: Transaction)] = []
    private var isTakingIn = false
    private weak var host: GraphHost?
    /// That of the host. Other threads do not ask the host for it: it has to go away in its own.
    private var thread: HostThread?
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
        self.thread = host?.thread
        self.signal = signal
        self.versionAttr = versionAttr.map { WeakAttribute($0) }
    }

    /// Connects the value, with what it is now, to a view that takes the place of the one that had it.
    func connect(host: GraphHost, signal: Attribute<Void>, versionAttr: Attribute<UInt64>) {
        self.host = host
        self.thread = host.thread
        self.signal = WeakAttribute(signal)
        self.versionAttr = WeakAttribute(versionAttr)
        before = []
    }

    /// Reads the current value without registering a graph dependency, so constructing `$state` snapshots the value
    /// passed to children without subscribing the caller to state writes [O: AtomicUI/Probes, `changes`].
    func peek() -> Value {
        if let thread, thread.isElsewhere {
            return HostThread.locked { fromElsewhere.last?.value ?? _value }
        }
        if host != nil, !before.isEmpty, Graph.isUpdating, let waiting = before.first {
            return waiting
        }
        return _value
    }

    /// Reads the current value, registering a dependency on `signal` when inside a graph evaluation, which sees the
    /// value of the transaction it is for.
    ///
    /// Another thread sees what it wrote last, and depends on nothing.
    public func get() -> Value {
        if let thread, thread.isElsewhere {
            return HostThread.locked { fromElsewhere.last?.value ?? _value }
        }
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
        if let thread, thread.isElsewhere {
            let transaction = _currentTransaction
            let isFirst = HostThread.locked {
                fromElsewhere.append((newValue, transaction))
                return fromElsewhere.count == 1
            }
            if isFirst { thread.run { [self] in takeInFromElsewhere() } }
            return
        }
        takeInFromElsewhere()
        write(newValue, isAboutToHappen: isAboutToHappen)
    }

    private func takeInFromElsewhere() {
        guard !isTakingIn else { return }
        isTakingIn = true
        defer { isTakingIn = false }
        // They stay until they are written here, so that who wrote them never reads what there was before.
        var writes = HostThread.locked { fromElsewhere }
        while !writes.isEmpty {
            for write in writes {
                withTransaction(write.transaction) { self.write(write.value, isAboutToHappen: false) }
            }
            writes = HostThread.locked {
                fromElsewhere.removeFirst(writes.count)
                return fromElsewhere
            }
        }
    }

    private func write(_ newValue: Value, isAboutToHappen: Bool) {
        guard let host else { return replace(with: newValue) }
        // Writing `@State` during a graph update is ignored by SwiftUI (`StoredLocationBase.set`), leaving the stored
        // value unchanged for subsequent callbacks in the same pass [O: AtomicUI/Probes, `restaurant-lists`].
        guard isAboutToHappen || !Graph.isUpdating else { return }
        let options = ComparisonOptions(mode: .equatableAlways).union(.copyOnWrite)
        guard !compareValues(_value, newValue, options: options) else { return }
        if first == nil { first = .some(_value) }
        before.append(_value)
        replace(with: newValue)
        host.enqueueWrite(StoredLocationWrite(location: self), isAboutToHappen: isAboutToHappen)
    }

    private func replace(with newValue: Value) {
        // What there was may run code of the program when it goes away, which must not find the lock taken.
        withExtendedLifetime(_value) { HostThread.locked { _value = newValue } }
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
