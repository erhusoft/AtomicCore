import Testing
import SwiftAttributeGraph
@_spi(Host) @testable import SAGCore

@Suite(.serialized) struct ViewInputsOutputsTests {
    @Test func step1GraphInputsViewInputsAndGraphValueShareHostAttributesAndRestoreCurrentSubgraph() {
        let sharedGraph = Graph()
        let outerSubgraph = sharedGraph.makeSubgraph(parent: sharedGraph.rootSubgraph)
        Subgraph.current = outerSubgraph
        defer { Subgraph.current = nil }

        let host = GraphHost(sharedGraph: sharedGraph)
        let baseNodes = sharedGraph.nodeCount

        var capturedValue: GraphValue<Int>?
        var capturedInputs: ViewInputs?

        host.onInstantiateOutputs = { host in
            GraphHost.inScope(of: host.data.rootSubgraph, in: host.data.graph) {
                let input = host.data.graph.makeInput(42, comparison: .equatableUnlessPOD)
                let inputs = ViewInputs(base: GraphInputs(host: host), owner: host.data.rootSubgraph)
                capturedValue = GraphValue(value: input)
                capturedInputs = inputs
            }
        }

        host.instantiateIfNeeded()

        let inputs = try! #require(capturedInputs)
        let graphValue = try! #require(capturedValue)

        // Same attribute IDs as GraphHost.Data (no extra nodes created for GraphInputs).
        #expect(inputs.base.time == host.data.time)
        #expect(inputs.base.environment == host.data.environment)
        #expect(inputs.base.transaction == host.data.transaction)
        #expect(inputs.owner == host.data.rootSubgraph)
        #expect(sharedGraph.value(of: graphValue.value) == 42)

        // Only 1 new node was created (the External<Int> root view value).
        #expect(sharedGraph.nodeCount == baseNodes + 1)

        // Subgraph.current was restored to the previous outer subgraph.
        #expect(Subgraph.current == outerSubgraph)
    }
}
