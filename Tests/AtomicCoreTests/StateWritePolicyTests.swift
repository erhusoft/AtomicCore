import Foundation
import Testing
@_spi(Host) import AtomicCore
import AtomicGraph

private struct StateValueHarness<Value>: DynamicProperty {
    @State var value: Value

    init(_ value: Value) {
        self._value = State(wrappedValue: value)
    }
}

private struct SelectiveEquality: Equatable {
    let value: Int

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.value == rhs.value || Set([lhs.value, rhs.value]) == Set([1, 2])
    }
}

private final class EvalCounter {
    var count = 0
}

private struct StateReadRule<Value>: Rule {
    let model: StateValueHarness<Value>
    let cache: DynamicPropertyCache.Instance
    let evaluations: EvalCounter

    var value: Value {
        evaluations.count += 1
        var resolved = model
        cache.update(&resolved)
        return resolved.value
    }
}

@Suite("StateWritePolicyTests", .serialized)
@MainActor
struct StateWritePolicyTests {
    @Test func equalStateWritesUseColdThenWarmComparisonAndDifferentWritesReevaluate() {
        checkStateWrites(initial: 7, equal: 7, different: 8)
        checkStateWrites(
            initial: 0.0,
            equalValues: [-0.0, 0.0],
            different: 1.0,
            allowColdFirstEqualWrite: true
        )
        checkStateWrites(
            initial: Array(0..<32),
            equalValues: (0..<3).map { _ in Array(0..<32) },
            different: Array(0..<31) + [99],
            allowColdFirstEqualWrite: true
        )
        checkStateWrites(
            initial: "State comparison uses a long string with a separate buffer.",
            equalValues: (0..<3).map { _ in
                String(bytes: Array("State comparison uses a long string with a separate buffer.".utf8), encoding: .utf8)!
            },
            different: "State comparison uses a changed long string with a separate buffer.",
            allowColdFirstEqualWrite: true
        )
        checkStateWrites(
            initial: SelectiveEquality(value: 1),
            equalValues: [SelectiveEquality(value: 2), SelectiveEquality(value: 1)],
            different: SelectiveEquality(value: 3),
            allowColdFirstEqualWrite: true
        )
    }

    private func checkStateWrites<Value: Equatable>(
        initial: Value,
        equal: Value,
        different: Value,
        allowColdFirstEqualWrite: Bool = false
    ) {
        checkStateWrites(
            initial: initial,
            equalValues: [equal],
            different: different,
            allowColdFirstEqualWrite: allowColdFirstEqualWrite
        )
    }

    private func checkStateWrites<Value: Equatable>(
        initial: Value,
        equalValues: [Value],
        different: Value,
        allowColdFirstEqualWrite: Bool = false
    ) {
        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)
        defer { withExtendedLifetime((graph, host)) {} }
        let contextGraph = host.data.context.graph
        let subgraph = Subgraph(graph: contextGraph)
        if host.data.rootSubgraph != contextGraph.rootSubgraph {
            host.data.rootSubgraph.addChild(subgraph)
        }
        let model = StateValueHarness(initial)
        let cache = DynamicPropertyCache.make(for: model, subgraph: subgraph, host: host)
        let evaluations = EvalCounter()

        let output: Attribute<Value> = GraphHost.inScope(of: subgraph, in: graph) {
            Attribute(StateReadRule(model: model, cache: cache, evaluations: evaluations))
        }

        #expect(output.value == initial)
        #expect(evaluations.count == 1)

        var writer = model
        var expectedEvaluations = 1
        for (index, equal) in equalValues.enumerated() {
            cache.update(&writer)
            writer.value = equal
            host.flushTransactions()

            #expect(output.value == equal)
            if index == 0, allowColdFirstEqualWrite {
                #expect(evaluations.count == expectedEvaluations || evaluations.count == expectedEvaluations + 1,
                        "the first equal write may be cold or prewarmed")
                expectedEvaluations = evaluations.count
            } else {
                #expect(evaluations.count == expectedEvaluations, "equal @State writes should follow cold then warm comparison behavior")
            }
        }

        cache.update(&writer)
        writer.value = different
        host.flushTransactions()

        #expect(output.value == different)
        expectedEvaluations += 1
        #expect(evaluations.count == expectedEvaluations, "a different @State write must reevaluate its dependent exactly once")
        subgraph.invalidate()
    }
}
