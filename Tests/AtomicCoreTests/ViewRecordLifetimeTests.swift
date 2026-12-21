import Testing
@_spi(Host) import AtomicCore
import AtomicGraph

@Suite("ViewRecordLifetimeTests")
@MainActor
struct ViewRecordLifetimeTests {
    private struct Button: Equatable, ViewRecordable {
        static var recordedPropertyNames: [String] { ["title"] }; var title: String }

    /// C12 step 4 (§5 test 4): a record lives with its subgraph. Invalidating the subgraph frees the body attribute, returns
    /// the graph's node count to its base, and marks the record removed so searches skip it.
    @Test
    func invalidatingTheSubgraphFreesTheRecordAndItsBody() {
        let graph = Graph()
        let base = graph.nodeCount
        let subgraph = Subgraph(graph: graph)
        let body = GraphHost.inScope(of: subgraph, in: graph) {
            Attribute(value: Button(title: "OK"))
        }
        let node = ViewRecordNode(record: ViewRecord(view: Button.self, body: body.erased), identifier: 1)
        node.attach(to: subgraph)
        #expect(graph.nodeCount == base + 1)
        #expect(!node.isRemoved)

        subgraph.invalidate()

        #expect(graph.nodeCount == base)
        #expect(node.isRemoved)
    }

    /// C12 step 6 (§5 test 6): `willRemove` runs once, before the subgraph frees the record's body.
    @Test
    func willRemoveRunsOnceBeforeTheBodyIsFreed() {
        let graph = Graph()
        let base = graph.nodeCount
        let subgraph = Subgraph(graph: graph)
        let body = GraphHost.inScope(of: subgraph, in: graph) {
            Attribute(value: Button(title: "OK"))
        }
        let node = ViewRecordNode(record: ViewRecord(view: Button.self, body: body.erased), identifier: 1)
        var calls = 0
        var nodeCountDuringWillRemove = -1
        node.willRemove = {
            calls += 1
            nodeCountDuringWillRemove = graph.nodeCount
        }
        node.attach(to: subgraph)

        subgraph.invalidate()

        #expect(calls == 1)
        #expect(nodeCountDuringWillRemove == base + 1)
        #expect(graph.nodeCount == base)
    }
}
