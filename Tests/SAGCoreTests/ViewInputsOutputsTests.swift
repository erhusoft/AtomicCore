import Testing
import SwiftAttributeGraph
@_spi(Host) @testable import SAGCore

extension GraphHostTests {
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
                let input = host.data.graph.makeInput(42, comparison: .comparison(.equatableUnlessPOD))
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
                    comparison: .comparison(.equatableUnlessPOD)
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
        #expect((rootSubgraph).isValid)
        #expect(sharedGraph.flags(of: rule) == GraphHost.updateOutputsFlag)
        #expect(sharedGraph.nodeCount == baseBeforeHost + 7 + 2)

        // 2. host.rootOutputs[SummaryOutputKey.self] is a WeakAttribute whose .attribute resolves to `rule`.
        let weakOut: WeakAttribute<String> = try! #require(host.rootOutputs[SummaryOutputKey.self])
        #expect(sharedGraph.attribute(of: weakOut) == rule)

        // 3. uninstantiate frees rootSubgraph (both the root view input and the output rule): nodeCount returns to base + 7,
        // and the weak attribute resolves to nil.
        host.uninstantiate(immediately: true)
        #expect(!(rootSubgraph).isValid)
        #expect(sharedGraph.nodeCount == baseBeforeHost + 7)
        #expect(sharedGraph.attribute(of: weakOut) == nil)
        #expect(host.rootOutputs[SummaryOutputKey.self] == nil)
    }

    @Test func step3RenderEvaluatesRootOutputBeforeReadOutputsAndCutsOnEqualRootViewWrite() {
        let sharedGraph = Graph()
        let host = GraphHost(sharedGraph: sharedGraph)
        let rootCounter = Counter()

        var rootViewInput: Attribute<Int>?

        host.onInstantiateOutputs = { host in
            _ = host.makeRootView(10) { value, _ in
                rootViewInput = value.value
                let outRule = host.data.graph.makeRule(
                    BodyCountRule(input: value.value, counter: rootCounter),
                    comparison: .comparison(.equatableUnlessPOD)
                )
                var outputs = ViewOutputs()
                outputs[SummaryOutputKey.self] = outRule
                return outputs
            }
        }

        // 1. First render(at:): evaluates root output rule once during updateOutputs(at:) BEFORE readOutputs runs;
        // inside readOutputs, rootCounter.runs must not increase.
        var runsBeforeRead1 = -1
        var runsAfterRead1 = -1
        let val1: String? = host.render(at: Time(seconds: 1.0)) { host in
            runsBeforeRead1 = rootCounter.runs
            let result: String? = host.readRootOutput(for: SummaryOutputKey.self)
            runsAfterRead1 = rootCounter.runs
            return result
        }
        #expect(val1 == "v=10,run=1")
        #expect(runsBeforeRead1 == 1, "evaluated during updateOutputs before readOutputs")
        #expect(runsAfterRead1 == 1, "reading weak root output does not evaluate the rule")

        let viewInput = try! #require(rootViewInput)

        // 2. runTransaction writing a different view value (20) + render: 2 evaluations and new value.
        var runsBeforeRead2 = -1
        var runsAfterRead2 = -1
        host.runTransaction(Transaction(id: 2)) { host in
            host.data.graph.setValue(20, for: viewInput)
        }
        let val2: String? = host.render(at: Time(seconds: 2.0)) { host in
            runsBeforeRead2 = rootCounter.runs
            let result: String? = host.readRootOutput(for: SummaryOutputKey.self)
            runsAfterRead2 = rootCounter.runs
            return result
        }
        #expect(val2 == "v=20,run=2")
        #expect(runsBeforeRead2 == 2)
        #expect(runsAfterRead2 == 2)

        // 3. runTransaction writing an equal view value (20) + render: equality cut keeps evaluations at 2.
        host.runTransaction(Transaction(id: 3)) { host in
            host.data.graph.setValue(20, for: viewInput)
        }
        let val3: String? = host.render(at: Time(seconds: 3.0)) { host in
            host.readRootOutput(for: SummaryOutputKey.self)
        }
        #expect(val3 == "v=20,run=2")
        #expect(rootCounter.runs == 2, "equal view value is cut at the input")
    }
    }
}
