import AtomicGraph

/// A live element managed by a ``DynamicContainer`` (`DynamicContainerItem` / `DynamicContainerInfo.makeItem` in Apple's
/// SwiftUICore [O, FASE1_INVENTARIO #14, FASE4 §2, DISENO-C4 §2]).
@_spi(Host) public struct DynamicItem<ID: Hashable> {
    /// Stable identity key of the element [O, DISENO-C4 §2-3].
    public let id: ID

    /// The child subgraph that owns every attribute created for this element [O, FASE4 §2-3, DISENO-C4 §2].
    public let subgraph: Subgraph

    /// The view outputs produced when the element was built in ``subgraph`` [O, DISENO-C3 §2, DISENO-C4 §2].
    public internal(set) var outputs: ViewOutputs

    /// Where the views of the element are among those that come and go.
    var scope: LifecycleScope?
    /// Source and item slots in the enclosing container's swap-with-last removal-order list.
    var sourceSlot: RemovalSlot?
    var itemSlot: RemovalSlot?

    /// Current insertion/removal phase of the element [O, FASE4 §7.1, DISENO-C4 §2].
    public internal(set) var phase: DynamicItemPhase

    /// Creates a dynamic item entry.
    @_spi(Host) public init(
        id: ID,
        subgraph: Subgraph,
        outputs: ViewOutputs,
        phase: DynamicItemPhase = .inserted
    ) {
        self.id = id
        self.subgraph = subgraph
        self.outputs = outputs
        self.phase = phase
    }
}
