import SwiftAttributeGraph

/// The gesture graph: a graph of its own, separate from the view graph, as in Apple's `GestureGraph` with its own
/// `GraphHost.Data` [O, FASE2 §1: `GestureGraph` Data.init; D1 in DISENO-C11-GESTOS].
@_spi(Host) public final class GestureHost {
    /// The attribute graph used only by gestures.
    @_spi(Host) public let graph: Graph

    /// Creates a gesture host with its own graph.
    @_spi(Host) public init() {
        self.graph = Graph()
    }
}
