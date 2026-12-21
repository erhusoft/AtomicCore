import Testing
@_spi(Host) import AtomicCore
import AtomicGraph

@Suite("StateTests")
@MainActor
struct StateTests {

    @Test
    func step3DynamicPropertyStateBindingStoredLocationAndSubgraphInvalidation() {
        struct CounterModel: DynamicProperty {
            @State var count: Int = 0
            @State var label: String = "a"
        }

        final class Counter { var value = 0 }

        struct CountReadRule: Rule {
            let model: CounterModel
            let cache: DynamicPropertyCache.Instance
            let reads: Counter
            var value: Int {
                reads.value += 1
                var resolved = model
                cache.update(&resolved)
                return resolved.count
            }
        }

        struct LabelReadRule: Rule {
            let model: CounterModel
            let cache: DynamicPropertyCache.Instance
            let reads: Counter
            var value: String {
                reads.value += 1
                var resolved = model
                cache.update(&resolved)
                return resolved.label
            }
        }

        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)
        defer { withExtendedLifetime((graph, host)) {} }

        let countReads = Counter()
        let labelReads = Counter()

        let baseNodes = graph.nodeCount

        let contextGraph = host.data.context.graph
        let subgraph = Subgraph(graph: contextGraph)
        if host.data.rootSubgraph != contextGraph.rootSubgraph {
            host.data.rootSubgraph.addChild(subgraph)
        }
        let model = CounterModel()
        let cache = DynamicPropertyCache.make(for: model, subgraph: subgraph, host: host)

        let countAttr: Attribute<Int> = GraphHost.inScope(of: subgraph, in: graph) {
            Attribute(CountReadRule(model: model, cache: cache, reads: countReads))
        }
        let labelAttr: Attribute<String> = GraphHost.inScope(of: subgraph, in: graph) {
            Attribute(LabelReadRule(model: model, cache: cache, reads: labelReads))
        }

        let initial = host.render(at: Time(seconds: 1.0)) { _ in
            (countAttr.value, labelAttr.value)
        }
        #expect(initial.0 == 0)
        #expect(initial.1 == "a")
        #expect(countReads.value == 1)
        #expect(labelReads.value == 1)

        var resolved = model
        cache.update(&resolved)

        // Mutating State.wrappedValue enqueues write in host.asyncTransaction without calling setNeedsUpdate.
        resolved.count = 10

        let afterCountWrite = host.render(at: Time(seconds: 2.0)) { _ in
            (countAttr.value, labelAttr.value)
        }
        #expect(afterCountWrite.0 == 10)
        #expect(afterCountWrite.1 == "a")
        #expect(countReads.value == 2)
        #expect(labelReads.value == 1)

        // Binding reads and writes through State.projectedValue.
        let binding: Binding<Int> = resolved.$count
        #expect(binding.wrappedValue == 10)
        binding.wrappedValue = 25

        let afterBindingWrite = host.render(at: Time(seconds: 3.0)) { _ in
            countAttr.value
        }
        #expect(afterBindingWrite == 25)
        #expect(countReads.value == 3)
        #expect(labelReads.value == 1)

        subgraph.invalidate()
        #expect(graph.nodeCount == baseNodes)
    }

    @Test
    func storedLocationAcceptsOptionalHostAndWeakAttributeSignal() {
        struct SignalRule: Rule {
            static var comparisonMode: ComparisonMode { .equatableAlways }
            var value: Void { () }
        }

        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)
        defer { withExtendedLifetime((graph, host)) {} }
        let contextGraph = host.data.context.graph
        let subgraph = Subgraph(graph: contextGraph)
        if host.data.rootSubgraph != contextGraph.rootSubgraph {
            host.data.rootSubgraph.addChild(subgraph)
        }
        let signal: Attribute<Void> = GraphHost.inScope(of: subgraph, in: graph) {
            Attribute(SignalRule())
        }
        let weakSignal = WeakAttribute(signal)

        let withHost = StoredLocation(initialValue: 1, host: host as GraphHost?, signal: weakSignal)
        #expect(withHost.get() == 1)

        let withoutHost = StoredLocation(initialValue: 2, host: nil, signal: weakSignal)
        #expect(withoutHost.get() == 2)
        withoutHost.set(3)
        #expect(withoutHost.get() == 3)
    }
}
