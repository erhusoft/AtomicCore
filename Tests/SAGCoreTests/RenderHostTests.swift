import Testing
@_spi(Host) import SAGCore
import SwiftAttributeGraph

@Suite("RenderHostTests")
struct RenderHostTests {
    final class Runs { var count = 0 }

    /// C10 step 1 (DISENO-C10 D1): invalidating properties through the renderer records them on the host and does not
    /// run any rule by itself.
    @Test
    func step1InvalidatePropertiesMarksTheHostWithoutRunningRules() {
        let host = GraphHost(sharedGraph: Graph())
        let renderer = HeadlessViewRenderer(host: host)
        let runs = Runs()
        let graph = host.data.graph
        let attr = GraphHost.inScope(of: host.data.rootSubgraph, in: graph) {
            graph.makeRule { runs.count += 1; return runs.count }
        }
        _ = graph.value(of: attr)
        #expect(runs.count == 1)

        renderer.invalidateProperties([.size], mayDeferUpdate: true)

        #expect(host.invalidatedProperties == [.size])
        #expect(runs.count == 1)
    }
}
