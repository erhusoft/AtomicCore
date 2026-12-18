import AtomicGraph

/// The preferences a view subtree exports, one value per key.
struct PreferenceValues {
    private struct Entry {
        let key: ObjectIdentifier
        var value: Any
        /// Folds the value of a later sibling into an earlier one, using the key's `reduce`.
        let reduce: (Any, Any) -> Any
    }

    private var entries: [Entry] = []

    subscript<K: PreferenceKey>(key: K.Type) -> K.Value? {
        get {
            entries.first { $0.key == ObjectIdentifier(key) }?.value as? K.Value
        }
        set {
            entries.removeAll { $0.key == ObjectIdentifier(key) }
            guard let newValue else { return }
            entries.append(Entry(key: ObjectIdentifier(key), value: newValue) { first, second in
                guard var accumulated = first as? K.Value, let next = second as? K.Value else { return first }
                K.reduce(value: &accumulated, nextValue: { next })
                return accumulated
            })
        }
    }

    /// Adds the values of a later sibling.
    mutating func combine(_ later: PreferenceValues) {
        for entry in later.entries {
            if let index = entries.firstIndex(where: { $0.key == entry.key }) {
                entries[index].value = entry.reduce(entries[index].value, entry.value)
            } else {
                entries.append(entry)
            }
        }
    }
}

/// The output holding the preferences of a view subtree.
enum PreferenceOutputKey: ViewOutputKey {
    typealias Value = PreferenceValues
}

private struct CombinedPreferencesRule: Rule {
    let parts: () -> [Attribute<PreferenceValues>?]

    var value: PreferenceValues {
        var combined = PreferenceValues()
        for part in parts() {
            if let part { combined.combine(part.value) }
        }
        return combined
    }
}

/// The preferences of several parts, following the parts that `parts` reads.
func makeCombinedPreferences(
    in owner: Subgraph,
    parts: @escaping () -> [Attribute<PreferenceValues>?]
) -> Attribute<PreferenceValues> {
    owner.apply { Attribute(CombinedPreferencesRule(parts: parts)) }
}

/// The preferences of a fixed set of parts, or `nil` when none of them exports any.
func combinePreferences(_ parts: [ViewOutputs], in owner: Subgraph) -> Attribute<PreferenceValues>? {
    let exported = parts.compactMap { $0[PreferenceOutputKey.self] }
    guard exported.count > 1 else { return exported.first }
    return makeCombinedPreferences(in: owner) { exported }
}

private struct PreferenceUpdateRule: Rule {
    let child: Attribute<PreferenceValues>?
    let update: (inout PreferenceValues) -> Void

    var value: PreferenceValues {
        var values = child?.value ?? PreferenceValues()
        update(&values)
        return values
    }
}

/// Calls the action of `onPreferenceChange` with the first value and with every later one that differs. Values that are
/// not `Equatable` cannot be compared, so every evaluation reaches the action.
private struct PreferenceActionRule<Key: PreferenceKey>: StatefulRule {
    typealias Value = Bool

    let preferences: Attribute<PreferenceValues>?
    let modifier: Attribute<_PreferenceActionModifier<Key>>
    var last: Key.Value?

    mutating func updateValue() {
        let next = preferences?.value[Key.self] ?? Key.defaultValue
        let action = modifier.value.action
        if let last, isEqual(last, next) {
            value = false
            return
        }
        last = next
        Update.enqueueAction { action(next) }
        value = true
    }

    private func isEqual(_ first: Key.Value, _ second: Key.Value) -> Bool {
        func open<T: Equatable>(_ first: T) -> Bool { (second as? T) == first }
        guard let first = first as? any Equatable else { return false }
        return open(first)
    }
}

extension _AnchorWritingModifier {
    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        let child = outputs[PreferenceOutputKey.self]
        let frame = inputs.owner.apply { Attribute(value: Optional<LayoutRect>.none) }
        let weakFrame = WeakAttribute(frame)
        let last = LastAnchorFrame()
        weak let host = inputs.base.host
        outputs[PreferenceOutputKey.self] = inputs.owner.apply {
            Attribute(PreferenceUpdateRule(child: child) { values in
                guard let frame = frame.value else { return }
                let modifier = value.value
                values[Key.self] = modifier.transform(modifier.anchor.anchor(in: frame))
            })
        }
        wrapNode(&outputs, owner: inputs.owner) { child in
            child.redrawing { bounds in
                if last.value != bounds, let host {
                    last.value = bounds
                    host.asyncTransaction { _ in
                        weakFrame.attribute?.value = bounds
                    }
                }
                return child.items(in: bounds)
            }
        }
        return outputs
    }
}

private final class LastAnchorFrame {
    var value: LayoutRect?
}

extension _PreferenceWritingModifier {
    nonisolated public static func _makeView(
        modifier: _GraphValue<_PreferenceWritingModifier<K>>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let child = outputs[PreferenceOutputKey.self]
        let written = modifier.value
        outputs[PreferenceOutputKey.self] = inputs.owner.apply {
            Attribute(PreferenceUpdateRule(child: child) { values in values[K.self] = written.value.value })
        }
        return outputs
    }
}

extension _PreferenceTransformModifier {
    nonisolated public static func _makeView(
        modifier: _GraphValue<_PreferenceTransformModifier<Key>>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let child = outputs[PreferenceOutputKey.self]
        let transform = modifier.value
        outputs[PreferenceOutputKey.self] = inputs.owner.apply {
            Attribute(PreferenceUpdateRule(child: child) { values in
                var value = values[Key.self] ?? Key.defaultValue
                transform.value.transform(&value)
                values[Key.self] = value
            })
        }
        return outputs
    }
}

extension _PreferenceActionModifier {
    nonisolated public static func _makeView(
        modifier: _GraphValue<_PreferenceActionModifier<Key>>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        let outputs = body(_Graph(), inputs)
        let preferences = outputs[PreferenceOutputKey.self]
        let value = modifier.value
        inputs.owner.apply {
            let action = Attribute(PreferenceActionRule(preferences: preferences, modifier: value))
            // Nobody reads it, so it is updated with the outputs on each frame.
            action.setFlags(GraphHost.updateOutputsFlag.rawValue)
            _ = action.value
        }
        return outputs
    }
}

extension View {
    /// Performs `action` with the value of `key` in this view's subtree, at first and whenever it changes.
    nonisolated public func onPreferenceChange<K: PreferenceKey>(
        _ key: K.Type = K.self,
        perform action: @escaping (K.Value) -> Void
    ) -> ModifiedContent<Self, _PreferenceActionModifier<K>> where K.Value: Equatable {
        modifier(_PreferenceActionModifier(key: key, action: action))
    }

    /// Changes the value that this view's subtree exports for `key`.
    nonisolated public func transformPreference<K: PreferenceKey>(
        _ key: K.Type = K.self,
        _ callback: @escaping (inout K.Value) -> Void
    ) -> ModifiedContent<Self, _PreferenceTransformModifier<K>> {
        modifier(_PreferenceTransformModifier(key: key, transform: callback))
    }
}

extension GraphHost {
    /// The value the whole view exports for `key`, or `nil` when no view exports it. A platform reads it to show what
    /// views ask of their window, such as a toolbar.
    @_spi(Host) public func readRootPreference<K: PreferenceKey>(_ key: K.Type) -> K.Value? {
        readRootOutput(for: PreferenceOutputKey.self)?[key]
    }
}
