import AtomicGraph

/// Outputs produced by a view's graph construction (`SwiftUI._ViewOutputs`, 41 base symbols [O, DISENO-FRONTERA §2,
/// DISENO-C3 §1-2]).
///
/// In C3, `ViewOutputs` provides a typed key-value store indexed by ``ViewOutputKey`` [?, DISENO-C3 §2, §7.3]. The
/// exact internal fields of Apple's `_ViewOutputs` are [?]; later phases (C6 preferences, C7 layout, C8 display list)
/// add concrete output keys.
public struct ViewOutputs {
    /// Weak equivalents of the root outputs stored on ``GraphHost`` (`AGCreateWeakAttribute` [O, FASE2 §4, DISENO-C3 §2]).
    @_spi(Host) public struct Weak {
        private var storage: [ObjectIdentifier: Any] = [:]

        /// Creates an empty weak output map.
        @_spi(Host) public init() {}

        fileprivate init(storage: [ObjectIdentifier: Any]) {
            self.storage = storage
        }

        /// Accesses the weak attribute for `key`, or `nil` if not present.
        @_spi(Host) public subscript<K: ViewOutputKey>(key: K.Type) -> WeakAttribute<K.Value>? {
            get { storage[ObjectIdentifier(key)] as? WeakAttribute<K.Value> }
            set { storage[ObjectIdentifier(key)] = newValue }
        }
    }

    private struct Entry {
        let key: ObjectIdentifier
        let erased: AnyAttribute
        let typed: Any
        let makeWeak: () -> Any
    }

    /// In the order in which they were set. There are too few of them to look them up in another way.
    private var entries: [Entry] = []

    /// Creates an empty `ViewOutputs` container.
    @_spi(Host) public init() {}

    /// Accesses the output attribute for `key`, or `nil` if not present [?, DISENO-C3 §2].
    @_spi(Host) public subscript<K: ViewOutputKey>(key: K.Type) -> Attribute<K.Value>? {
        get {
            let id = ObjectIdentifier(key)
            return entries.first { $0.key == id }?.typed as? Attribute<K.Value>
        }
        set {
            let id = ObjectIdentifier(key)
            let place = entries.firstIndex { $0.key == id }
            guard let attribute = newValue else {
                if let place { entries.remove(at: place) }
                return
            }
            let entry = Entry(
                key: id,
                erased: attribute.erased,
                typed: attribute,
                makeWeak: { WeakAttribute(attribute) }
            )
            if let place { entries[place] = entry } else { entries.append(entry) }
        }
    }

    /// All stored output attributes as type-erased `AnyAttribute` handles, in the order in which they were set.
    ///
    /// The host marks them in this order, and an update goes by the order of the marks, so it has to be the same each time
    /// that the program runs.
    @_spi(Host) public var all: [AnyAttribute] {
        entries.map(\.erased)
    }

    /// Converts all stored output attributes into `WeakAttribute` handles (`AGCreateWeakAttribute` [O, DISENO-C3 §2]).
    @_spi(Host) public func mapToWeak() -> Weak {
        var weakStorage: [ObjectIdentifier: Any] = [:]
        for entry in entries {
            weakStorage[entry.key] = entry.makeWeak()
        }
        return Weak(storage: weakStorage)
    }
}
