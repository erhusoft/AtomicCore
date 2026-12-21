import Testing
@_spi(Host) import AtomicCore
import AtomicGraph

@Suite("RenderHostTests")
@MainActor
struct RenderHostTests {
    final class Runs { var count = 0 }

    private struct CountingRule: Rule {
        let runs: Runs

        var value: Int {
            runs.count += 1
            return runs.count
        }
    }

    /// C10 step 1 (DISENO-C10 D1): invalidating properties through the renderer records them on the host and does not
    /// run any rule by itself.
    @Test
    func step1InvalidatePropertiesMarksTheHostWithoutRunningRules() {
        let host = GraphHost(sharedGraph: Graph())
        let renderer = HeadlessViewRenderer(host: host)
        let runs = Runs()
        let graph = host.data.graph
        let attr = GraphHost.inScope(of: host.data.rootSubgraph, in: graph) {
            Attribute(CountingRule(runs: runs))
        }
        _ = attr.value
        #expect(runs.count == 1)

        renderer.invalidateProperties([.size], mayDeferUpdate: true)

        #expect(host.invalidatedProperties == [.size])
        #expect(runs.count == 1)
    }
}

@Suite("RenderStepTwoTests")
@MainActor
struct RenderStepTwoTests {
    private struct ScaleTenRule: Rule {
        let input: Attribute<Int>

        var value: Int {
            input.value * 10
        }
    }

    /// C10 step 2 (DISENO-C10 §6.2): rendering updates the graph and returns what the reader reads from the host.
    @Test
    func step2RenderUpdatesTheGraphAndReturnsTheReadOutput() {
        let host = GraphHost(sharedGraph: Graph())
        let renderer = HeadlessViewRenderer(host: host)
        let graph = host.data.graph
        let input = GraphHost.inScope(of: host.data.rootSubgraph, in: graph) { Attribute(value: 1) }
        let output = GraphHost.inScope(of: host.data.rootSubgraph, in: graph) {
            Attribute(ScaleTenRule(input: input))
        }

        let first = renderer.render(at: Time(seconds: 0)) { _ in output.value }
        #expect(first == 10)

        input.value = 4
        let second = renderer.render(at: Time(seconds: 0)) { _ in output.value }
        #expect(second == 40)
    }
}

@Suite("WithUpdateTests")
@MainActor
struct WithUpdateTests {
    final class Runs { var count = 0 }

    private struct WithUpdateReadRule: Rule {
        let runs: Runs
        let other: Attribute<Int>
        let input: Attribute<Int>

        var value: Int {
            runs.count += 1
            _ = other.value
            return GraphHost.withUpdate { input.value }
        }
    }

    /// C10 step 3 (DISENO-C10 D3): reading inside `withUpdate` creates no dependency edge, as the C9 transaction read.
    @Test
    func step3ReadingInsideWithUpdateCreatesNoEdge() {
        let graph = Graph()
        let runs = Runs()
        let (input, rule) = graph.rootSubgraph.apply {
            let input = Attribute(value: 1)
            let other = Attribute(value: 0)
            let rule = Attribute(WithUpdateReadRule(runs: runs, other: other, input: input))
            return (input, rule)
        }

        #expect(rule.value == 1)
        #expect(runs.count == 1)

        input.value = 9
        #expect(rule.value == 1)
        #expect(runs.count == 1)
        withExtendedLifetime(graph) {}
    }
}

@Suite("HeadlessEndToEndTests")
@MainActor
struct HeadlessEndToEndTests {
    private struct DoubleRule: Rule {
        let input: Attribute<Int>

        var value: Int {
            input.value * 2
        }
    }

    private struct AddOneRule: Rule {
        let input: Attribute<Int>

        var value: Int {
            input.value + 1
        }
    }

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

            let input = GraphHost.inScope(of: root, in: graph) { Attribute(value: 2) }
            let doubled = GraphHost.inScope(of: root, in: graph) { Attribute(DoubleRule(input: input)) }
            let shifted = GraphHost.inScope(of: root, in: graph) { Attribute(AddOneRule(input: doubled)) }

            #expect(renderer.render(at: Time(seconds: 0)) { _ in shifted.value } == 5)

            input.value = 10
            #expect(renderer.render(at: Time(seconds: 0)) { _ in shifted.value } == 21)
        }
        #expect(graph.nodeCount == baseNodes)
    }
}

@Suite("HeadlessDepthTests")
@MainActor
struct HeadlessDepthTests {
    private struct IncrementRule: Rule {
        let input: Attribute<Int>

        var value: Int {
            input.value + 1
        }
    }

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
                let input = Attribute(value: index)
                inputs.append(input)
                views.append(Attribute(IncrementRule(input: input)))
            }
        }

        let total = renderer.render(at: Time(seconds: 0)) { _ in
            views.reduce(0) { $0 + $1.value }
        }
        #expect(total == (1...20_000).reduce(0, +))

        inputs[19_999].value = 100
        let updated = renderer.render(at: Time(seconds: 0)) { _ in
            views[19_999].value
        }
        #expect(updated == 101)
    }
}
