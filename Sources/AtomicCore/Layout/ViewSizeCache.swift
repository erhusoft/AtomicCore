/// A cache of at most three measured sizes keyed by the exact proposal [O, FASE7 §3 `ViewSizeCache` over `Cache3`;
/// the replacement policy is first in, first out [?]].
@_spi(Host) public final class ViewSizeCache {
    private var entries: [(key: ProposedLayoutSize, value: LayoutSize)] = []

    /// Creates an empty cache.
    @_spi(Host) public init() {}

    /// Returns the cached size for `proposal`, or computes, stores and returns it with `makeValue` [O, FASE7 §3].
    @_spi(Host) public func get(_ proposal: ProposedLayoutSize, makeValue: () -> LayoutSize) -> LayoutSize {
        for entry in entries where entry.key == proposal {
            return entry.value
        }
        let value = makeValue()
        if entries.count == 3 {
            entries.removeFirst()
        }
        entries.append((proposal, value))
        return value
    }

    /// Removes every entry.
    @_spi(Host) public func clear() {
        entries.removeAll()
    }
}
