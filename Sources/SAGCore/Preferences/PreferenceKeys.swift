/// An ordered set of preference key types requested by the host (`GraphHost.Data.$hostPreferenceKeys`,
/// `External<PreferenceKeys>`) [O, FASE2 §1.2, FASE5 §2, FASE6 §1].
///
/// In Apple's SwiftUICore, `PreferenceKeys` stores `PreferenceKey.Type` entries with `add`, `remove`, `contains`, and
/// `==` [O, FASE6 §1]. Until C5 introduces `PreferenceKey`, entries are represented by `ObjectIdentifier` [?].
@_spi(Host) public struct PreferenceKeys: Equatable, Sendable {
    private var keys: [ObjectIdentifier] = []

    /// Creates an empty preference key set [O, FASE6 §1 `PreferenceKeys.init()`].
    @_spi(Host) public init() {}

    /// Whether the set is empty.
    @_spi(Host) public var isEmpty: Bool { keys.isEmpty }

    /// Number of keys in the set.
    @_spi(Host) public var count: Int { keys.count }

    /// Returns whether `keyType` is present in the set [O, FASE6 §1 `PreferenceKeys.contains`].
    @_spi(Host) public func contains(_ keyType: Any.Type) -> Bool {
        keys.contains(ObjectIdentifier(keyType))
    }

    /// Inserts `keyType` in order if not already present [O, FASE6 §1 `PreferenceKeys.add`].
    @_spi(Host) public mutating func add(_ keyType: Any.Type) {
        let id = ObjectIdentifier(keyType)
        if !keys.contains(id) {
            keys.append(id)
        }
    }

    /// Removes `keyType` if present [O, FASE6 §1 `PreferenceKeys.remove`].
    @_spi(Host) public mutating func remove(_ keyType: Any.Type) {
        let id = ObjectIdentifier(keyType)
        keys.removeAll { $0 == id }
    }
}
