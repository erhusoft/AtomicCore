import Testing
@_spi(Host) import SAGCore
import SwiftAttributeGraph

@Suite("GestureHostTests")
struct GestureHostTests {
    /// C11 step 1 (DISENO-C11 D1): the gesture graph is separate from the view graph; nodes created in one do not appear
    /// in the other.
    @Test
    func step1GestureGraphIsSeparateFromTheViewGraph() {
        let viewGraph = Graph()
        let viewHost = GraphHost(sharedGraph: viewGraph)
        let gestures = GestureHost()

        let viewBase = viewGraph.nodeCount
        let gestureBase = gestures.graph.nodeCount
        #expect(gestures.graph !== viewGraph)

        _ = GraphHost.inScope(of: viewHost.data.rootSubgraph, in: viewGraph) { viewGraph.makeInput(1) }
        #expect(viewGraph.nodeCount == viewBase + 1)
        #expect(gestures.graph.nodeCount == gestureBase)
    }
}
