import SwiftAttributeGraph

/// The gesture graph: a graph of its own, separate from the view graph, as in Apple's `GestureGraph` with its own
/// `GraphHost.Data` [O, FASE2 §1; D1 and D3 in DISENO-C11-GESTOS]. It owns a `GraphHost`, so destroying it invalidates
/// its nodes and subgraphs.
@_spi(Host) public final class GestureHost {
    /// The attribute graph used only by gestures.
    @_spi(Host) public let graph: Graph

    /// The host that owns the gesture graph's subgraphs. Released with this object.
    @_spi(Host) public let host: GraphHost

    /// Creates a gesture host with its own graph.
    @_spi(Host) public init() {
        let graph = Graph()
        self.graph = graph
        self.host = GraphHost(sharedGraph: graph)
    }
}
