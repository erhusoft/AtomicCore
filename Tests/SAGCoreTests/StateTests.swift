import Testing
@_spi(Host) import SAGCore
import SwiftAttributeGraph

@Suite("StateTests")
struct StateTests {

    @Test
    func step3DynamicPropertyStateBindingStoredLocationAndSubgraphInvalidation() {
        struct CounterModel: DynamicProperty {
            @State var count: Int = 0
            @State var label: String = "a"
        }

        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)

        var countReads = 0
        var labelReads = 0

        let baseNodes = graph.nodeCount

        let subgraph = host.data.context.makeSubgraph(parent: host.data.rootSubgraph)
        let model = CounterModel()
        let cache = DynamicPropertyCache.make(for: model, subgraph: subgraph, host: host)

        let countAttr: Attribute<Int> = GraphHost.inScope(of: subgraph, in: graph) {
            graph.makeRule {
                countReads += 1
                var resolved = model
                cache.update(&resolved)
                return resolved.count
            }
        }
        let labelAttr: Attribute<String> = GraphHost.inScope(of: subgraph, in: graph) {
            graph.makeRule {
                labelReads += 1
                var resolved = model
                cache.update(&resolved)
                return resolved.label
            }
        }

        let initial = host.render(at: Time(seconds: 1.0)) { _ in
            (graph.value(of: countAttr), graph.value(of: labelAttr))
        }
        #expect(initial.0 == 0)
        #expect(initial.1 == "a")
        #expect(countReads == 1)
        #expect(labelReads == 1)

        var resolved = model
        cache.update(&resolved)

        // Mutating State.wrappedValue enqueues write in host.asyncTransaction without calling setNeedsUpdate.
        resolved.count = 10

        let afterCountWrite = host.render(at: Time(seconds: 2.0)) { _ in
            (graph.value(of: countAttr), graph.value(of: labelAttr))
        }
        #expect(afterCountWrite.0 == 10)
        #expect(afterCountWrite.1 == "a")
        #expect(countReads == 2)
        #expect(labelReads == 1)

        // Binding reads and writes through State.projectedValue.
        let binding: Binding<Int> = resolved.$count
        #expect(binding.wrappedValue == 10)
        binding.wrappedValue = 25

        let afterBindingWrite = host.render(at: Time(seconds: 3.0)) { _ in
            graph.value(of: countAttr)
        }
        #expect(afterBindingWrite == 25)
        #expect(countReads == 3)
        #expect(labelReads == 1)

        graph.invalidate(subgraph)
        #expect(graph.nodeCount == baseNodes)
    }

    @Test
    func storedLocationAcceptsOptionalHostAndWeakAttributeSignal() {
        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)
        let subgraph = host.data.context.makeSubgraph(parent: host.data.rootSubgraph)
        let signal: Attribute<Void> = GraphHost.inScope(of: subgraph, in: graph) {
            graph.makeRule({ () }, comparison: .stateWrite)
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
