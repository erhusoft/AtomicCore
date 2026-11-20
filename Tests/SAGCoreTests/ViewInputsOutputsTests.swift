import Testing
import SwiftAttributeGraph
@_spi(Host) @testable import SAGCore

@Suite(.serialized) struct ViewInputsOutputsTests {
    private enum SummaryOutputKey: ViewOutputKey {
        typealias Value = String
    }

    private struct BodyCountRule: Rule {
        let input: Attribute<Int>
        let counter: Counter
        var value: String {
            counter.runs += 1
            return "v=\(input.value),run=\(counter.runs)"
        }
    }

    private final class Counter {
        var runs = 0
    }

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

    @Test func step2ViewOutputsViewOutputKeyAndMakeRootViewOwnRuleInRootSubgraphFlagItAndStoreWeakOutput() {
        let sharedGraph = Graph()
        let baseBeforeHost = sharedGraph.nodeCount
        let host = GraphHost(sharedGraph: sharedGraph)
        let counter = Counter()

        var builtRule: Attribute<String>?
        host.onInstantiateOutputs = { host in
            _ = host.makeRootView(10) { value, inputs in
                #expect(inputs.owner == host.data.rootSubgraph)
                let rule = host.data.graph.makeRule(
                    BodyCountRule(input: value.value, counter: counter),
                    comparison: .equatableUnlessPOD
                )
                builtRule = rule
                var outputs = ViewOutputs()
                outputs[SummaryOutputKey.self] = rule
                return outputs
            }
        }

        host.instantiateIfNeeded()

        let rule = try! #require(builtRule)
        let rootSubgraph = host.data.rootSubgraph

        // 1. Owned by rootSubgraph, flagged with updateOutputsFlag (0x1), and total nodes = baseBeforeHost + 7 + 2.
        #expect(sharedGraph.isValid(rootSubgraph))
        #expect(sharedGraph.flags(of: rule) == GraphHost.updateOutputsFlag)
        #expect(sharedGraph.nodeCount == baseBeforeHost + 7 + 2)

        // 2. host.rootOutputs[SummaryOutputKey.self] is a WeakAttribute whose .attribute resolves to `rule`.
        let weakOut: WeakAttribute<String> = try! #require(host.rootOutputs[SummaryOutputKey.self])
        #expect(sharedGraph.attribute(of: weakOut) == rule)

        // 3. uninstantiate frees rootSubgraph (both the root view input and the output rule): nodeCount returns to base + 7,
        // and the weak attribute resolves to nil.
        host.uninstantiate(immediately: true)
        #expect(!sharedGraph.isValid(rootSubgraph))
        #expect(sharedGraph.nodeCount == baseBeforeHost + 7)
        #expect(sharedGraph.attribute(of: weakOut) == nil)
        #expect(host.rootOutputs[SummaryOutputKey.self] == nil)
    }
}
