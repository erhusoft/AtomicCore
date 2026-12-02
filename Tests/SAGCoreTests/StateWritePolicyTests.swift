import Testing
@_spi(Host) import SAGCore
import SwiftAttributeGraph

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

@Suite("StateWritePolicyTests", .serialized)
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
        let subgraph = host.data.context.makeSubgraph(parent: host.data.rootSubgraph)
        let model = StateValueHarness(initial)
        let cache = DynamicPropertyCache.make(for: model, subgraph: subgraph, host: host)
        var evaluations = 0

        let output: Attribute<Value> = GraphHost.inScope(of: subgraph, in: graph) {
            graph.makeRule {
                evaluations += 1
                var resolved = model
                cache.update(&resolved)
                return resolved.value
            }
        }

        #expect(graph.value(of: output) == initial)
        #expect(evaluations == 1)

        var writer = model
        var expectedEvaluations = 1
        for (index, equal) in equalValues.enumerated() {
            cache.update(&writer)
            writer.value = equal
            host.flushTransactions()

            #expect(graph.value(of: output) == equal)
            if index == 0, allowColdFirstEqualWrite {
                #expect(evaluations == expectedEvaluations || evaluations == expectedEvaluations + 1,
                        "the first equal write may be cold or prewarmed")
                expectedEvaluations = evaluations
            } else {
                #expect(evaluations == expectedEvaluations, "equal @State writes should follow cold then warm comparison behavior")
            }
        }

        cache.update(&writer)
        writer.value = different
        host.flushTransactions()

        #expect(graph.value(of: output) == different)
        expectedEvaluations += 1
        #expect(evaluations == expectedEvaluations, "a different @State write must reevaluate its dependent exactly once")
        subgraph.invalidate()
    }
}
