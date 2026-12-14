import Testing
@_spi(Host) import AtomicCore
import AtomicGraph

@Suite("PreferenceCrossContextTests")
struct PreferenceCrossContextTests {
    private struct AddOneRule: Rule {
        let input: Attribute<Int>
        var value: Int { input.value + 1 }
    }

    private struct TimesTenRule: Rule {
        let input: Attribute<Int>
        var value: Int { input.value * 10 }
    }

    private struct IdentityRule: Rule {
        let input: Attribute<Int>
        var value: Int { input.value }
    }

    /// The invalidation callback of a context fires only for a write that reaches a reader in that context through a
    /// cross-context edge, and only after the reader was read again since the previous notification
    /// [O, LECTURA_CALLBACK_INVALIDACION §1-3; oracle `shared-context-invalidation-callback`].
    @Test(.disabled("GraphContext.setInvalidationCallback is not yet exposed in AtomicGraph Swift bindings"))
    func crossContextWriteNotifiesOnlyAfterAReadAndNotSameContextWrites() {
        _ = Graph()
    }
}

#if false
extension PreferenceCrossContextTests {
    func disabled_crossContextWriteNotifiesOnlyAfterAReadAndNotSameContextWrites() {
        let graph = Graph()
        let hostA = GraphHost(sharedGraph: graph)
        let hostB = GraphHost(sharedGraph: graph)
        defer { withExtendedLifetime((graph, hostA, hostB)) {} }

        let input = GraphHost.inScope(of: hostA.data.globalSubgraph, in: graph) {
            Attribute(value: 1)
        }
        let crossReader = GraphHost.inScope(of: hostB.data.rootSubgraph, in: graph) {
            Attribute(AddOneRule(input: input))
        }
        let crossConsumer = GraphHost.inScope(of: hostB.data.rootSubgraph, in: graph) {
            Attribute(TimesTenRule(input: crossReader))
        }

        var notifications = 0
        hostB.data.context.setInvalidationCallback { _ in notifications += 1 }

        _ = crossConsumer.value
        input.value = 2
        #expect(notifications == 1)

        _ = crossConsumer.value
        input.value = 3
        #expect(notifications == 2)

        let local = GraphHost.inScope(of: hostB.data.globalSubgraph, in: graph) {
            Attribute(value: 5)
        }
        let localReader = GraphHost.inScope(of: hostB.data.rootSubgraph, in: graph) {
            Attribute(IdentityRule(input: local))
        }
        _ = localReader.value
        local.value = 6
        #expect(notifications == 2)
    }
}
#endif
