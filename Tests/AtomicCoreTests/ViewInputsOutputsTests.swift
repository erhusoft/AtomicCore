import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

extension GraphHostTests {
    @Suite(.serialized) @MainActor
 struct ViewInputsOutputsTests {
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

    private enum OutputKeyA: ViewOutputKey { typealias Value = Int }
    private enum OutputKeyB: ViewOutputKey { typealias Value = Int }
    private enum OutputKeyC: ViewOutputKey { typealias Value = Int }
    private enum OutputKeyD: ViewOutputKey { typealias Value = Int }
    private enum OutputKeyE: ViewOutputKey { typealias Value = Int }
    private enum OutputKeyF: ViewOutputKey { typealias Value = Int }

    /// The order in which the root outputs are marked is the one that an update goes by.
    @Test func theOutputsAreInTheOrderInWhichTheyWereSet() {
        let graph = Graph()
        defer { withExtendedLifetime(graph) {} }
        let subgraph = Subgraph(graph: graph)
        let made = subgraph.apply { (0..<8).map { Attribute(value: $0) } }
        var outputs = ViewOutputs()
        #expect(outputs.all.isEmpty)
        outputs[OutputKeyD.self] = made[0]
        outputs[OutputKeyA.self] = made[1]
        outputs[OutputKeyF.self] = made[2]
        outputs[OutputKeyB.self] = made[3]
        outputs[OutputKeyE.self] = made[4]
        outputs[OutputKeyC.self] = made[5]
        #expect(outputs.all == made[0..<6].map(\.erased))

        // Another attribute for a key goes where the one before was.
        outputs[OutputKeyF.self] = made[6]
        #expect(outputs[OutputKeyF.self] == made[6])
        #expect(outputs.all == [0, 1, 6, 3, 4, 5].map { made[$0].erased })

        // One that was taken out goes last if it is set again.
        outputs[OutputKeyA.self] = nil
        outputs[OutputKeyA.self] = nil
        #expect(outputs[OutputKeyA.self] == nil)
        #expect(outputs.all == [0, 6, 3, 4, 5].map { made[$0].erased })
        outputs[OutputKeyA.self] = made[7]
        #expect(outputs.all == [0, 6, 3, 4, 5, 7].map { made[$0].erased })

        let weak = outputs.mapToWeak()
        #expect(weak[OutputKeyD.self]?.attribute == made[0] && weak[OutputKeyA.self]?.attribute == made[7])
    }

    @Test func step1GraphInputsViewInputsAndGraphValueShareHostAttributesAndRestoreCurrentSubgraph() {
        let sharedGraph = Graph()
        let outerSubgraph = Subgraph(graph: sharedGraph)
        Subgraph.current = outerSubgraph
        defer { Subgraph.current = nil }

        let host = GraphHost(sharedGraph: sharedGraph)
        let baseNodes = sharedGraph.nodeCount

        var capturedValue: GraphValue<Int>?
        var capturedInputs: ViewInputs?

        host.onInstantiateOutputs = { host in
            GraphHost.inScope(of: host.data.rootSubgraph, in: host.data.graph) {
                let input = Attribute(value: 42)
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
        #expect(graphValue.value.value == 42)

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
                let rule = Attribute(BodyCountRule(input: value.value, counter: counter))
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
        #expect(rule.flags == GraphHost.updateOutputsFlag.rawValue)
        #expect(sharedGraph.nodeCount == baseBeforeHost + 7 + 2)

        // 2. host.rootOutputs[SummaryOutputKey.self] is a WeakAttribute whose .attribute resolves to `rule`.
        let weakOut: WeakAttribute<String> = try! #require(host.rootOutputs[SummaryOutputKey.self])
        #expect(weakOut.attribute == rule)

        // 3. uninstantiate frees rootSubgraph (both the root view input and the output rule): nodeCount returns to base + 7,
        // and the weak attribute resolves to nil.
        host.uninstantiate(immediately: true)
        #expect(!(rootSubgraph).isValid)
        #expect(sharedGraph.nodeCount == baseBeforeHost + 7)
        #expect(weakOut.attribute == nil)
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
                let outRule = Attribute(BodyCountRule(input: value.value, counter: rootCounter))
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
        host.runTransaction(Transaction(id: 2)) { _ in
            viewInput.value = 20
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
        host.runTransaction(Transaction(id: 3)) { _ in
            viewInput.value = 20
        }
        let val3: String? = host.render(at: Time(seconds: 3.0)) { host in
            host.readRootOutput(for: SummaryOutputKey.self)
        }
        #expect(val3 == "v=20,run=2")
        #expect(rootCounter.runs == 2, "equal view value is cut at the input")
    }
    }
}
