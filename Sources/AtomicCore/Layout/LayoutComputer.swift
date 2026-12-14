/// The value an attribute holds for a layout node: an engine and a generation [O, FASE7 §2-3 `LayoutComputer`].
///
/// Two computers are equal when they share the same engine instance and the same generation [O, FASE7 §3:
/// `LayoutComputer.==` compares two words by identity]. A new engine, or a new generation on the same engine, is a
/// change.
@_spi(Host) public struct LayoutComputer: Equatable {
    /// The engine that measures and places the node.
    @_spi(Host) public let engine: LayoutEngineBox
    /// The generation of the engine that produced this computer.
    @_spi(Host) public let generation: UInt32

    /// Creates a computer for `engine` at `generation`.
    @_spi(Host) public init(engine: LayoutEngineBox, generation: UInt32) {
        self.engine = engine
        self.generation = generation
    }

    /// Equal when the engine instance and the generation are the same.
    @_spi(Host) public static func == (lhs: LayoutComputer, rhs: LayoutComputer) -> Bool {
        lhs.engine === rhs.engine && lhs.generation == rhs.generation
    }
}
