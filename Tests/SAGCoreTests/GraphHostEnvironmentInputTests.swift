import Testing
@_spi(Host) @testable import SAGCore
import SwiftAttributeGraph

private enum RootInputIntKey: EnvironmentKey {
    static let defaultValue: Int = 10
}

private enum RootInputOtherKey: EnvironmentKey {
    static let defaultValue: Int = 0
}

private extension EnvironmentValues {
    var rootInputInt: Int {
        get { self[RootInputIntKey.self] }
        set { self[RootInputIntKey.self] = newValue }
    }

    var rootInputOther: Int {
        get { self[RootInputOtherKey.self] }
        set { self[RootInputOtherKey.self] = newValue }
    }
}

@Suite("GraphHostEnvironmentInputTests", .serialized)
@MainActor
struct GraphHostEnvironmentInputTests {

    @Test
    func samePropertyListIdentityDoesNotPropagateWhileNewEqualListPropagatesWithoutReevaluatingBody() {
        final class Counters {
            var rootEnvObserverRuns = 0
            var keyPathBodyRuns = 0
            var keyPathValue = -1
            var fullEnvBodyRuns = 0
            var fullEnvValue = -1
        }

        struct KeyPathView: View {
            @Environment(\.rootInputInt) var value
            let counters: Counters

            var body: some View {
                counters.keyPathBodyRuns += 1
                counters.keyPathValue = value
                return Color.clear
            }
        }

        struct FullEnvView: View {
            @Environment(\.self) var env
            let counters: Counters

            var body: some View {
                counters.fullEnvBodyRuns += 1
                counters.fullEnvValue = env.rootInputInt
                return Color.clear
            }
        }

        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)
        let counters = Counters()

        struct RootEnvObserverRule: Rule {
            let environment: Attribute<EnvironmentValues>
            let counters: Counters

            var value: Int {
                counters.rootEnvObserverRuns += 1
                _ = environment.value
                return counters.rootEnvObserverRuns
            }
        }

        var observerAttr: Attribute<Int>!
        host.onInstantiateOutputs = { h in
            observerAttr = GraphHost.inScope(of: h.data.rootSubgraph, in: h.data.graph) {
                Attribute(RootEnvObserverRule(environment: h.data.environment, counters: counters))
            }
            _ = h.makeRootView(KeyPathView(counters: counters)) { value, inputs in
                KeyPathView._makeView(view: value, inputs: inputs)
            }
        }
        host.instantiateIfNeeded()

        // Also host a @Environment(\.self) view on a second host sharing the same root-input pattern.
        let fullGraph = Graph()
        let fullHost = GraphHost(sharedGraph: fullGraph)
        fullHost.onInstantiateOutputs = { h in
            _ = h.makeRootView(FullEnvView(counters: counters)) { value, inputs in
                FullEnvView._makeView(view: value, inputs: inputs)
            }
        }
        fullHost.instantiateIfNeeded()

        // 1. Seed both hosts with an explicit PropertyList containing rootInputInt = 10.
        var initialEnv = EnvironmentValues()
        initialEnv.rootInputInt = 10
        host.setEnvironment(initialEnv)
        fullHost.setEnvironment(initialEnv)

        host.render(at: Time(seconds: 0.0)) { _ in }
        _ = observerAttr.value
        fullHost.render(at: Time(seconds: 0.0)) { _ in }

        #expect(counters.rootEnvObserverRuns == 1)
        #expect(counters.keyPathBodyRuns == 1)
        #expect(counters.keyPathValue == 10)
        #expect(counters.fullEnvBodyRuns == 1)
        #expect(counters.fullEnvValue == 10)

        // 2. Writing the exact same PropertyList instance (even with an attached tracker) must NOT propagate.
        host.setEnvironment(initialEnv)
        host.setEnvironment(initialEnv.withTracker(PropertyListTracker()))
        host.render(at: Time(seconds: 0.1)) { _ in }
        _ = observerAttr.value
        #expect(counters.rootEnvObserverRuns == 1, "same PropertyList identity must cut at GraphHost.data.environment")
        #expect(counters.keyPathBodyRuns == 1)

        // 3. Writing a NEW PropertyList instance with the same effective content (rootInputInt = 10):
        //    root input must propagate dirty, but neither @Environment(\.keyPath) nor @Environment(\.self) body should reevaluate.
        var freshEqualEnv = EnvironmentValues()
        freshEqualEnv.rootInputInt = 10
        #expect(!initialEnv.propertyList.isIdentical(to: freshEqualEnv.propertyList))
        #expect(initialEnv.propertyList.contentEquals(freshEqualEnv.propertyList))

        host.setEnvironment(freshEqualEnv)
        fullHost.setEnvironment(freshEqualEnv)
        host.render(at: Time(seconds: 0.2)) { _ in }
        _ = observerAttr.value
        fullHost.render(at: Time(seconds: 0.2)) { _ in }

        #expect(counters.rootEnvObserverRuns == 2, "new PropertyList instance must propagate dirty from GraphHost.data.environment")
        #expect(counters.keyPathBodyRuns == 1, "unchanged @Environment(\\.rootInputInt) must not reevaluate body")
        #expect(counters.fullEnvBodyRuns == 1, "unchanged @Environment(\\.self) used key must not reevaluate body")

        // 4. Control: changing an unread key propagates at root, does not reevaluate @Environment(\.self),
        //    and changing the read key DOES reevaluate both.
        var unreadChangeEnv = freshEqualEnv
        unreadChangeEnv.rootInputOther = 99
        fullHost.setEnvironment(unreadChangeEnv)
        fullHost.render(at: Time(seconds: 0.3)) { _ in }
        #expect(counters.fullEnvBodyRuns == 1)

        var realChangeEnv = unreadChangeEnv
        realChangeEnv.rootInputInt = 20
        host.setEnvironment(realChangeEnv)
        fullHost.setEnvironment(realChangeEnv)
        host.render(at: Time(seconds: 0.4)) { _ in }
        fullHost.render(at: Time(seconds: 0.4)) { _ in }
        #expect(counters.keyPathBodyRuns == 2)
        #expect(counters.keyPathValue == 20)
        #expect(counters.fullEnvBodyRuns == 2)
        #expect(counters.fullEnvValue == 20)
    }
}
