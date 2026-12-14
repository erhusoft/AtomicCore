/// The 16-bit content seed derived from a version [O, FASE8 §1 `DisplayList.Seed`]. A version of zero gives zero;
/// any other version gives an odd seed.
@_spi(Host) public enum DisplaySeed {
    /// The seed of `version`: `((v >> 16) * 33 ^ v) << 1 | 1`, truncated to 16 bits, or 0 for version 0.
    @_spi(Host) public static func of(version: DisplayVersion) -> UInt16 {
        let v = version.value
        guard v != 0 else { return 0 }
        let mixed = ((v >> 16) &* 33) ^ v
        return UInt16(truncatingIfNeeded: (mixed << 1) | 1)
    }

    /// The seed after an invalidation: `~seed | 1` when the seed is non-zero, otherwise unchanged [O, FASE8 §1
    /// `Seed.invalidate()`].
    @_spi(Host) public static func invalidate(seed: UInt16) -> UInt16 {
        seed == 0 ? 0 : (~seed | 1)
    }
}
