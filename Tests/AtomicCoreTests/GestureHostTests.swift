import Testing
@_spi(Host) import AtomicCore
import AtomicGraph

@Suite("GestureHostTests")
@MainActor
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

        _ = GraphHost.inScope(of: viewHost.data.rootSubgraph, in: viewGraph) { Attribute(value: 1) }
        #expect(viewGraph.nodeCount == viewBase + 1)
        #expect(gestures.graph.nodeCount == gestureBase)
    }
}

@Suite("GestureHostOwnershipTests")
@MainActor
struct GestureHostOwnershipTests {
    /// C11 step 5 (DISENO-C11 D3, principle 2 of AGENTS.md): destroying the gesture host returns its nodes to the base.
    @Test
    func step5DestroyingTheGestureHostReturnsItsNodesToBase() {
        var gestures: GestureHost? = GestureHost()
        let graph = gestures!.graph
        let base = 0

        _ = GraphHost.inScope(of: gestures!.host.data.rootSubgraph, in: graph) {
            (0..<10).map { Attribute(value: $0) }
        }
        #expect(graph.nodeCount > base)

        gestures = nil
        #expect(graph.nodeCount == base)
    }
}
