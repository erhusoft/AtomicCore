/// The version counter of one host. Apple uses a process-wide counter [O, FASE8 §1 `0x1ee145628`]; this is per host on
/// purpose, because a global counter is state without an owner [D1 in DISENO-C8].
@_spi(Host) public final class DisplayVersionSource {
    private var current: Int = 0

    /// Creates a counter that starts before its first version.
    @_spi(Host) public init() {}

    /// Advances the counter and returns the new version.
    @_spi(Host) public func next() -> DisplayVersion {
        current += 1
        return DisplayVersion(value: current)
    }
}
