import Testing
import SwiftAttributeGraph
@_spi(Host) @testable import SAGCore

@Suite struct GraphHostTests {
    @Test func creationBuildsContextTwoSubgraphsAndSevenGlobalHostInputsWithFASE4ScopePattern() {
        let sharedGraph = Graph()
        let outerSubgraph = sharedGraph.makeSubgraph(parent: sharedGraph.rootSubgraph)
        Subgraph.current = outerSubgraph
        defer { Subgraph.current = nil }

        let baseNodes = sharedGraph.counter(for: .nodes)
        let baseSubgraphs = sharedGraph.counter(for: .subgraphs)

        let host = GraphHost(sharedGraph: sharedGraph)
        let data = host.data

        // 1. A shared context on the engine graph with its user context pointer set to the host (FASE2 §1.1, §1.3).
        #expect(data.graph === sharedGraph)
        #expect(data.context.owningGraph === sharedGraph)
        #expect(data.context !== sharedGraph.defaultContext)
        #expect(data.context.context != nil)
        #expect(GraphHost.from(context: data.context) === host)

        // 2. Two subgraphs: globalSubgraph and child rootSubgraph linked under globalSubgraph (FASE2 §1.1, FASE4 §2).
        #expect(sharedGraph.isValid(data.globalSubgraph))
        #expect(sharedGraph.isValid(data.rootSubgraph))
        #expect(data.globalSubgraph != data.rootSubgraph)
        #expect(sharedGraph.isAncestor(data.globalSubgraph, of: data.rootSubgraph))
        #expect(sharedGraph.graphContext(of: data.globalSubgraph) === data.context)
        #expect(sharedGraph.graphContext(of: data.rootSubgraph) === data.context)
        #expect(sharedGraph.counter(for: .subgraphs) == baseSubgraphs + 2)

        // 3. The previous current subgraph was restored after creation (FASE4 §2/§3).
        #expect(Subgraph.current == outerSubgraph)

        // 4. Seven host input attributes owned by globalSubgraph (FASE2 §1.1, §4, FASE5 §2).
        #expect(sharedGraph.counter(for: .nodes) == baseNodes + 7)
        let sevenInputs: [AnyAttribute] = [
            data.time.erased,
            data.environment.erased,
            data.transaction.erased,
            data.updateSeed.erased,
            data.transactionSeed.erased,
            data.isHiddenForReuse.erased,
            data.hostPreferenceKeys.erased,
        ]
        #expect(Set(sevenInputs).count == 7)
        #expect(sharedGraph.graphContext(of: data.time) === data.context)
        #expect(sharedGraph.graphContext(of: data.environment) === data.context)
        #expect(sharedGraph.graphContext(of: data.transaction) === data.context)
        #expect(sharedGraph.graphContext(of: data.updateSeed) === data.context)
        #expect(sharedGraph.graphContext(of: data.transactionSeed) === data.context)
        #expect(sharedGraph.graphContext(of: data.isHiddenForReuse) === data.context)
        #expect(sharedGraph.graphContext(of: data.hostPreferenceKeys) === data.context)

        // Verify initial values of the 7 attributes can be read without running rules.
        #expect(sharedGraph.value(of: data.time) == Time.zero)
        #expect(sharedGraph.value(of: data.environment) == EnvironmentValues())
        #expect(sharedGraph.value(of: data.transaction) == Transaction())
        #expect(sharedGraph.value(of: data.updateSeed) == VersionSeed.zero)
        #expect(sharedGraph.value(of: data.transactionSeed) == VersionSeed.zero)
        #expect(sharedGraph.value(of: data.isHiddenForReuse) == false)
        #expect(sharedGraph.value(of: data.hostPreferenceKeys) == PreferenceKeys())
        #expect(sharedGraph.counter(for: .transactions) == 0)

        // Verify child rootSubgraph owns none of the 7 host inputs (invalidating child leaves all 7 alive).
        sharedGraph.invalidate(data.rootSubgraph)
        #expect(sharedGraph.counter(for: .nodes) == baseNodes + 7)
        #expect(sharedGraph.counter(for: .subgraphs) == baseSubgraphs + 1)
    }
}
