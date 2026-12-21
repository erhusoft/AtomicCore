import Testing
@_spi(Host) import AtomicCore
import AtomicGraph

@Suite("ViewRecordDepthTests")
@MainActor
struct ViewRecordDepthTests {
    private struct Leaf: Equatable, ViewRecordable {
        static var recordedPropertyNames: [String] { ["level"] }; var level: Int }

    /// C12 step 5 (§5 test 5): a search through 20,000 nested levels works without recursion.
    @Test
    func findReachesTheDeepestLevelOfA20000LevelChain() {
        let graph = Graph()
        let body = graph.rootSubgraph.apply { Attribute(value: 0) }.erased
        let depth = 20_000
        let root = ViewRecordNode(record: ViewRecord(view: Leaf.self, body: body), identifier: 0)
        var tail = root
        for level in 1...depth {
            let next = ViewRecordNode(record: ViewRecord(view: Leaf.self, body: body), identifier: level)
            tail.children = [next]
            tail = next
        }

        #expect(root.find(matching: Leaf.self, identifier: depth) === tail)
        #expect(root.find(matching: Leaf.self, identifier: depth + 1) == nil)

        // Release the chain without recursion: collect the nodes with an explicit stack, then clear their children,
        // so no deinit has to walk the whole chain.
        var pending = [root]
        var nodes: [ViewRecordNode] = []
        while let node = pending.popLast() {
            nodes.append(node)
            pending.append(contentsOf: node.children)
        }
        for node in nodes { node.children = [] }
    }
}
