/// A child of a prioritized stack: its engine and its layout priority [O, FASE7 §3 `layoutPriority` as measured].
@_spi(Host) public struct PrioritizedChild {
    /// The child's engine.
    @_spi(Host) public let engine: LayoutEngineBox
    /// Higher values receive the space left over first.
    @_spi(Host) public let priority: Double

    /// Creates a prioritized child.
    @_spi(Host) public init(engine: LayoutEngineBox, priority: Double) {
        self.engine = engine
        self.priority = priority
    }

    /// Creates a prioritized child with a whole priority.
    @_spi(Host) public init(engine: LayoutEngineBox, priority: Int) {
        self.init(engine: engine, priority: Double(priority))
    }
}
