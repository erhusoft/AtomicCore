/// The version of a display list item: the update pass that produced it [O, FASE8 §1 `DisplayList.Version`].
@_spi(Host) public struct DisplayVersion: Equatable, Hashable, Sendable {
    /// The raw version number.
    @_spi(Host) public var value: Int

    /// Creates a version from its raw number.
    @_spi(Host) public init(value: Int) {
        self.value = value
    }

    /// The larger of the two versions [O, FASE8 §1 `Version.combine(with:)`: `max`].
    @_spi(Host) public func combined(with other: DisplayVersion) -> DisplayVersion {
        DisplayVersion(value: max(value, other.value))
    }
}
