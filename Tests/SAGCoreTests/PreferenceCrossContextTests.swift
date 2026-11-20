import Testing
@_spi(Host) import SAGCore
import SwiftAttributeGraph

@Suite("PreferenceCrossContextTests")
struct PreferenceCrossContextTests {
    /// The invalidation callback of a context fires only for a write that reaches a reader in that context through a
    /// cross-context edge, and only after the reader was read again since the previous notification
    /// [O, LECTURA_CALLBACK_INVALIDACION §1-3; oracle `shared-context-invalidation-callback`].
    @Test
    func crossContextWriteNotifiesOnlyAfterAReadAndNotSameContextWrites() {
        let graph = Graph()
        let hostA = GraphHost(sharedGraph: graph)
        let hostB = GraphHost(sharedGraph: graph)

        let input = GraphHost.inScope(of: hostA.data.globalSubgraph, in: graph) {
            graph.makeInput(1)
        }
        let crossReader = GraphHost.inScope(of: hostB.data.rootSubgraph, in: graph) {
            graph.makeRule { graph.value(of: input) + 1 }
        }
        let crossConsumer = GraphHost.inScope(of: hostB.data.rootSubgraph, in: graph) {
            graph.makeRule { graph.value(of: crossReader) * 10 }
        }

        var notifications = 0
        hostB.data.context.setInvalidationCallback { _ in notifications += 1 }

        _ = graph.value(of: crossConsumer)
        graph.setValue(2, for: input)
        #expect(notifications == 1)

        _ = graph.value(of: crossConsumer)
        graph.setValue(3, for: input)
        #expect(notifications == 2)

        let local = GraphHost.inScope(of: hostB.data.globalSubgraph, in: graph) {
            graph.makeInput(5)
        }
        let localReader = GraphHost.inScope(of: hostB.data.rootSubgraph, in: graph) {
            graph.makeRule { graph.value(of: local) }
        }
        _ = graph.value(of: localReader)
        graph.setValue(6, for: local)
        #expect(notifications == 2)
    }
}
