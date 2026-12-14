/// A 32-bit version seed used by `GraphHost.Data` (`updateSeed`, `transactionSeed`) and preference values
/// (`PreferenceValues.seed`, `merge32`) [O, FASE5 §2, FASE6 §1/§4].
///
/// Whether `updateSeed` and `transactionSeed` in `GraphHost.Data` use `VersionSeed` or `UInt32` directly is [?].
@_spi(Host) public struct VersionSeed: Equatable, Hashable, Sendable {
    /// Raw 32-bit seed value [O, FASE6 §1 `merge32`].
    @_spi(Host) public var value: UInt32

    /// Initial zero seed.
    @_spi(Host) public static let zero = VersionSeed(value: 0)

    /// Invalid or uninitialized seed (`-1` as unsigned 32-bit, checked in `GraphHost.updatePreferences` [O, FASE6 §4]).
    @_spi(Host) public static let invalid = VersionSeed(value: UInt32.max)

    /// Creates a version seed with the given 32-bit value.
    @_spi(Host) public init(value: UInt32 = 0) {
        self.value = value
    }

    /// Returns the next seed by wrapping increment [?].
    @_spi(Host) public func advancing() -> VersionSeed {
        VersionSeed(value: value &+ 1)
    }
}
