/// Tracks environment keys read during a view's body evaluation and cuts downstream updates when none of the used
/// keys changed (`SwiftUI.PropertyList.Tracker`, `0x1e7885450`, `0x1e7886838` [O, FASE5 §1 #9-13, §3]).
@_spi(Host) public final class PropertyListTracker {
    private struct TrackedEntry {
        let value: Any
        let isDifferent: (PropertyList) -> Bool
    }

    private var used: [ObjectIdentifier: TrackedEntry] = [:]
    /// The tracker of the values that were not written, for a copy that was given some of its own.
    private let base: PropertyListTracker?
    /// The keys of the values that the copy was given, which say nothing of the ones around.
    private let written: Set<ObjectIdentifier>

    /// Creates an empty tracker.
    public init() { (base, written) = (nil, []) }

    private init(base: PropertyListTracker, written: Set<ObjectIdentifier>) { (self.base, self.written) = (base, written) }

    /// The tracker of a copy that is given a value for `key`: reading it there is not reading the one around.
    func writing<K: EnvironmentKey>(_ key: K.Type) -> PropertyListTracker {
        let id = ObjectIdentifier(key)
        return written.contains(id) ? self : PropertyListTracker(base: base ?? self, written: written.union([id]))
    }

    /// Reads `key` from `list` and records the observed value for future `hasDifferentUsedValues(_:)` checks
    /// (`PropertyList.Tracker.value(_:for:)` [O, FASE5 §1 #10, §3]).
    public func value<K: EnvironmentKey>(for key: K.Type, in list: PropertyList) -> K.Value {
        let id = ObjectIdentifier(key)
        if let base { return written.contains(id) ? list[key] : base.value(for: key, in: list) }
        if let existing = used[id], let typed = existing.value as? K.Value {
            return typed
        }
        let current = list[key]
        used[id] = TrackedEntry(
            value: current,
            isDifferent: { newList in
                !K._valuesEqual(current, newList[key])
            }
        )
        return current
    }

    /// Returns `true` if any previously tracked key has a different value in `list` according to
    /// `EnvironmentKey._valuesEqual` (`PropertyList.Tracker.hasDifferentUsedValues(_:)` [O, FASE5 §1 #9, §3]).
    public func hasDifferentUsedValues(_ list: PropertyList) -> Bool {
        for entry in used.values {
            if entry.isDifferent(list) {
                return true
            }
        }
        return false
    }

    /// Clears all tracked key entries (`PropertyList.Tracker.reset()` [O, FASE5 §1 #13]).
    public func reset() {
        used.removeAll(keepingCapacity: true)
    }
}
