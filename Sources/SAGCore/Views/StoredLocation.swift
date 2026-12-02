import SwiftAttributeGraph

/// Graph-backed mutable storage for `@State` values.
public final class StoredLocation<Value> {
    private var _value: Value
    private weak var host: GraphHost?
    private let signal: WeakAttribute<Void>
    private let versionAttr: Attribute<UInt64>?
    private var version: UInt64 = 0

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
        self.versionAttr = versionAttr
    }

    /// Reads the current value, registering a dependency on `signal` when inside a graph evaluation.
    public func get() -> Value {
        if let host {
            if let attr = signal.attribute {
                host.data.graph.value(of: attr)
            }
            if let versionAttr {
                _ = host.data.graph.value(of: versionAttr)
            }
        }
        return _value
    }

    /// Enqueues a state write in `host.asyncTransaction` without calling `setNeedsUpdate`.
    public func set(_ newValue: Value) {
        guard let host else {
            _value = newValue
            return
        }
        host.asyncTransaction(mutation: StoredLocationWrite(
            location: self,
            newValue: newValue,
            host: host,
            signal: signal
        ))
    }

    fileprivate func applyWrite(_ newValue: Value, on host: GraphHost) -> Bool {
        let options = ComparisonOptions(mode: .equatableAlways).union(.copyOnWrite)
        guard !compareValues(_value, newValue, options: options) else { return false }
        _value = newValue
        version &+= 1
        if let versionAttr {
            host.data.graph.setValue(version, for: versionAttr)
        }
        return true
    }
}

private struct StoredLocationWrite<Value>: GraphMutation {
    weak var location: StoredLocation<Value>?
    let newValue: Value
    weak var host: GraphHost?
    let signal: WeakAttribute<Void>

    func apply(to host: GraphHost) {
        guard let location else { return }
        guard location.applyWrite(newValue, on: host) else { return }
        if let attr = signal.attribute {
            host.data.graph.invalidateValue(of: attr)
        }
    }
}
