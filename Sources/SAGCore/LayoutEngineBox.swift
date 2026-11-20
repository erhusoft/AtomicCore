/// The engine of a layout computer: a measuring function and the size cache that belongs to it [O, FASE7 §3: the cache
/// lives in the engine instance].
@_spi(Host) public final class LayoutEngineBox {
    private var measure: (ProposedLayoutSize) -> LayoutSize
    private let cache = ViewSizeCache()

    /// Creates an engine with the measuring function `measure`.
    @_spi(Host) public init(measure: @escaping (ProposedLayoutSize) -> LayoutSize) {
        self.measure = measure
    }

    /// The size for `proposal`, from the cache when the same proposal was measured before on this engine.
    @_spi(Host) public func size(_ proposal: ProposedLayoutSize) -> LayoutSize {
        cache.get(proposal) { measure(proposal) }
    }

    /// Mutates the engine in place: the same instance, with a new measuring function, and an empty cache. A cached size
    /// is never served after the function changes, because a stale size is worse than one extra measurement.
    /// Apple's behaviour here is [?]; this is the conservative choice.
    @_spi(Host) public func replaceMeasure(_ newMeasure: @escaping (ProposedLayoutSize) -> LayoutSize) {
        measure = newMeasure
        cache.clear()
    }
}
