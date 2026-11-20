/// Tracks environment keys read during a view's body evaluation and cuts downstream updates when none of the used
/// keys changed (`SwiftUI.PropertyList.Tracker`, `0x1e7885450`, `0x1e7886838` [O, FASE5 §1 #9-13, §3]).
@_spi(Host) public final class PropertyListTracker {
    private struct TrackedEntry {
        let value: Any
        let isDifferent: (PropertyList) -> Bool
    }

    private var used: [ObjectIdentifier: TrackedEntry] = [:]

    /// Creates an empty tracker.
    public init() {}

    /// Reads `key` from `list` and records the observed value for future `hasDifferentUsedValues(_:)` checks
    /// (`PropertyList.Tracker.value(_:for:)` [O, FASE5 §1 #10, §3]).
    public func value<K: EnvironmentKey>(for key: K.Type, in list: PropertyList) -> K.Value {
        let id = ObjectIdentifier(key)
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
