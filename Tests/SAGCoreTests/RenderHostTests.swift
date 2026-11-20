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

@Suite("RenderStepTwoTests")
struct RenderStepTwoTests {
    /// C10 step 2 (DISENO-C10 §6.2): rendering updates the graph and returns what the reader reads from the host.
    @Test
    func step2RenderUpdatesTheGraphAndReturnsTheReadOutput() {
        let host = GraphHost(sharedGraph: Graph())
        let renderer = HeadlessViewRenderer(host: host)
        let graph = host.data.graph
        let input = GraphHost.inScope(of: host.data.rootSubgraph, in: graph) { graph.makeInput(1) }
        let output = GraphHost.inScope(of: host.data.rootSubgraph, in: graph) {
            graph.makeRule { graph.value(of: input) * 10 }
        }

        let first = renderer.render(at: Time(seconds: 0)) { _ in graph.value(of: output) }
        #expect(first == 10)

        graph.setValue(4, for: input)
        let second = renderer.render(at: Time(seconds: 0)) { _ in graph.value(of: output) }
        #expect(second == 40)
    }
}

@Suite("WithUpdateTests")
struct WithUpdateTests {
    final class Runs { var count = 0 }

    /// C10 step 3 (DISENO-C10 D3): reading inside `withUpdate` creates no dependency edge, as the C9 transaction read.
    @Test
    func step3ReadingInsideWithUpdateCreatesNoEdge() {
        let graph = Graph()
        let input = graph.makeInput(1)
        let other = graph.makeInput(0)
        let runs = Runs()
        let rule = graph.makeRule {
            runs.count += 1
            _ = graph.value(of: other)
            return GraphHost.withUpdate { graph.value(of: input) }
        }

        #expect(graph.value(of: rule) == 1)
        #expect(runs.count == 1)

        graph.setValue(9, for: input)
        #expect(graph.value(of: rule) == 1)
        #expect(runs.count == 1)
    }
}

@Suite("HeadlessEndToEndTests")
struct HeadlessEndToEndTests {
    /// C10 step 5: a headless host runs a small view graph end to end, and destroying the host returns the node count
    /// to its base (principle 2 of AGENTS.md: nothing persistent without an owner).
    @Test
    func step5HeadlessHostRunsAViewGraphEndToEndAndReleasesItsNodes() {
        let graph = Graph()
        let baseNodes = graph.nodeCount
        do {
            let host = GraphHost(sharedGraph: graph)
            let renderer = HeadlessViewRenderer(host: host)
            let root = host.data.rootSubgraph

            let input = GraphHost.inScope(of: root, in: graph) { graph.makeInput(2) }
            let doubled = GraphHost.inScope(of: root, in: graph) { graph.makeRule { graph.value(of: input) * 2 } }
            let shifted = GraphHost.inScope(of: root, in: graph) { graph.makeRule { graph.value(of: doubled) + 1 } }

            #expect(renderer.render(at: Time(seconds: 0)) { _ in graph.value(of: shifted) } == 5)

            graph.setValue(10, for: input)
            #expect(renderer.render(at: Time(seconds: 0)) { _ in graph.value(of: shifted) } == 21)
        }
        #expect(graph.nodeCount == baseNodes)
    }
}

@Suite("HeadlessDepthTests")
struct HeadlessDepthTests {
    /// C10 step 6 (DISENO-C10 §6.6): a headless render of 20.000 sibling views, without recursion. The views are flat
    /// siblings under the root subgraph, so the test checks the breadth of a tree of 20.000 leaves.
    @Test
    func step6RenderingTwentyThousandViewsDoesNotRecurse() {
        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)
        let renderer = HeadlessViewRenderer(host: host)
        let root = host.data.rootSubgraph

        var inputs: [Attribute<Int>] = []
        var views: [Attribute<Int>] = []
        inputs.reserveCapacity(20_000)
        views.reserveCapacity(20_000)
        GraphHost.inScope(of: root, in: graph) {
            for index in 0..<20_000 {
                let input = graph.makeInput(index)
                inputs.append(input)
                views.append(graph.makeRule { graph.value(of: input) + 1 })
            }
        }

        let total = renderer.render(at: Time(seconds: 0)) { _ in
            views.reduce(0) { $0 + graph.value(of: $1) }
        }
        #expect(total == (1...20_000).reduce(0, +))

        graph.setValue(100, for: inputs[19_999])
        let updated = renderer.render(at: Time(seconds: 0)) { _ in
            graph.value(of: views[19_999])
        }
        #expect(updated == 101)
    }
}
