import Testing
@_spi(Host) @testable import SAGCore
import SwiftAttributeGraph

private enum ArrayEnvKey: EnvironmentKey {
    static let defaultValue: [Int] = [1, 2, 3]
}

private enum UnusedIntKey: EnvironmentKey {
    static let defaultValue: Int = 0
}

private enum FirstSwitchKey: EnvironmentKey {
    static let defaultValue: Int = 10
}

private enum SecondSwitchKey: EnvironmentKey {
    static let defaultValue: Int = 20
}

private extension EnvironmentValues {
    var testArray: [Int] {
        get { self[ArrayEnvKey.self] }
        set { self[ArrayEnvKey.self] = newValue }
    }

    var unusedInt: Int {
        get { self[UnusedIntKey.self] }
        set { self[UnusedIntKey.self] = newValue }
    }

    var firstKey: Int {
        get { self[FirstSwitchKey.self] }
        set { self[FirstSwitchKey.self] = newValue }
    }

    var secondKey: Int {
        get { self[SecondSwitchKey.self] }
        set { self[SecondSwitchKey.self] = newValue }
    }
}

private final class ProbeCounters {
    var bodyEvaluations = 0
    var lastEnv: [Int] = []
    var lastState: [Int] = []
    var setState: (([Int]) -> Void)?
}

private struct ProbeView: View {
    @Environment(\.testArray) var envArray
    @State var stateArray: [Int] = Array([1, 2, 3])
    let counters: ProbeCounters

    var body: some View {
        counters.bodyEvaluations += 1
        counters.lastEnv = envArray
        counters.lastState = stateArray
        counters.setState = { newValue in
            stateArray = newValue
        }
        return Color.clear
    }
}

private func makeFreshArray(_ last: Int) -> [Int] {
    var array: [Int] = []
    array.append(1)
    array.append(2)
    array.append(last)
    return array
}

@Suite("EnvironmentStateWarmingTests", .serialized)
struct EnvironmentStateWarmingTests {
    @Test
    func part1ViewBodyRulePersistsAndUpdatesStateAcrossEvaluations() {
        struct StateOnlyView: View {
            @State var count: Int = 1
            let counters: ProbeCounters
            var body: some View {
                counters.bodyEvaluations += 1
                counters.lastState = [count]
                counters.setState = { values in
                    if let first = values.first { count = first }
                }
                return EmptyView()
            }
        }

        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)
        let counters = ProbeCounters()
        let subgraph = host.data.rootSubgraph

        let input: Attribute<StateOnlyView> = GraphHost.inScope(of: subgraph, in: graph) {
            graph.makeInput(StateOnlyView(counters: counters), comparison: .comparison(.equatableUnlessPOD))
        }
        let bodyAttr: Attribute<StateOnlyView.Body> = GraphHost.inScope(of: subgraph, in: graph) {
            graph.makeStatefulRule(
                ViewBodyRule(view: input, host: host, subgraph: subgraph),
                comparison: .comparison(.equatableUnlessPOD)
            )
        }

        _ = graph.value(of: bodyAttr)
        #expect(counters.bodyEvaluations == 1)
        #expect(counters.lastState == [1])

        counters.setState?([42])
        host.flushTransactions()
        _ = graph.value(of: bodyAttr)
        #expect(counters.bodyEvaluations == 2)
        #expect(counters.lastState == [42])

        // Replace external view input with a fresh StateOnlyView value (simulating parent update):
        // the persisted StoredLocation must survive and still report 42.
        graph.setValue(StateOnlyView(counters: counters), for: input)
        _ = graph.value(of: bodyAttr)
        #expect(counters.lastState == [42])
    }

    @Test
    func part2ViewBodyReadsAndUpdatesEnvironmentProperty() {
        struct EnvOnlyView: View {
            @Environment(\.testArray) var envArray
            let counters: ProbeCounters
            var body: some View {
                counters.bodyEvaluations += 1
                counters.lastEnv = envArray
                return EmptyView()
            }
        }

        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)
        let counters = ProbeCounters()
        let subgraph = host.data.rootSubgraph

        let bodyAttr: Attribute<EnvOnlyView.Body> = GraphHost.inScope(of: subgraph, in: graph) {
            let input = graph.makeInput(EnvOnlyView(counters: counters), comparison: .comparison(.equatableUnlessPOD))
            return graph.makeStatefulRule(
                ViewBodyRule(view: input, host: host, subgraph: subgraph),
                comparison: .comparison(.equatableUnlessPOD)
            )
        }

        _ = graph.value(of: bodyAttr)
        #expect(counters.bodyEvaluations == 1)
        #expect(counters.lastEnv == [1, 2, 3])

        var updatedEnv = EnvironmentValues()
        updatedEnv.testArray = makeFreshArray(4)
        host.setEnvironment(updatedEnv)
        _ = graph.value(of: bodyAttr)
        #expect(counters.bodyEvaluations == 2)
        #expect(counters.lastEnv == [1, 2, 4])
    }

    @Test
    func environmentChangeUpdatesBodyAndWarmsEqualStateWrite() {
        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)
        let counters = ProbeCounters()

        var outputs: ViewOutputs?
        host.onInstantiateOutputs = { h in
            outputs = h.makeRootView(ProbeView(counters: counters)) { value, inputs in
                ProbeView._makeView(view: value, inputs: inputs)
            }
        }
        host.instantiateIfNeeded()
        _ = outputs

        // Force initial graph evaluation.
        host.render(at: Time(seconds: 0.0)) { _ in }
        #expect(counters.bodyEvaluations == 1)
        #expect(counters.lastEnv == [1, 2, 3])

        // 1. Change environment from [1, 2, 3] to [1, 2, 4] to trigger EnvironmentBox update.
        let beforeEnv = counters.bodyEvaluations
        var updatedEnv = EnvironmentValues()
        updatedEnv.testArray = makeFreshArray(4)
        host.setEnvironment(updatedEnv)
        host.render(at: Time(seconds: 0.1)) { _ in }
        let envEvaluations = counters.bodyEvaluations - beforeEnv

        #expect(envEvaluations == 1, "changing environment [Int] must reevaluate ProbeView.body once")
        #expect(counters.lastEnv == [1, 2, 4])

        // 2. Write a newly allocated array with the same content to @State<[Int]>.
        let beforeState = counters.bodyEvaluations
        counters.setState?(makeFreshArray(3))
        host.render(at: Time(seconds: 0.2)) { _ in }
        let stateEvaluations = counters.bodyEvaluations - beforeState

        #expect(stateEvaluations == 0, "after environment warms [Int], equal @State write should not reevaluate body")
    }

    @Test
    func changingUnusedEnvironmentKeyDoesNotReevaluateBody() {
        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)
        let counters = ProbeCounters()

        host.onInstantiateOutputs = { h in
            _ = h.makeRootView(ProbeView(counters: counters)) { value, inputs in
                ProbeView._makeView(view: value, inputs: inputs)
            }
        }
        host.instantiateIfNeeded()
        host.render(at: Time(seconds: 0.0)) { _ in }
        #expect(counters.bodyEvaluations == 1)
        #expect(counters.lastEnv == [1, 2, 3])

        // Control: writing an equivalent EnvironmentValues cuts at data.environment.
        host.setEnvironment(EnvironmentValues())
        host.render(at: Time(seconds: 0.1)) { _ in }
        #expect(counters.bodyEvaluations == 1, "equivalent EnvironmentValues must not reevaluate body")

        // Change only an unused EnvironmentKey<Int>: ProbeView does not read unusedInt.
        var updatedEnv = EnvironmentValues()
        updatedEnv.unusedInt = 99
        host.setEnvironment(updatedEnv)
        host.render(at: Time(seconds: 0.2)) { _ in }

        #expect(counters.lastEnv == [1, 2, 3])
        #expect(counters.bodyEvaluations == 1, "changing an unused environment key must not reevaluate body")
    }

    @Test
    func twoKeyPathEnvironmentPropertiesAlwaysInvalidateBodyAcrossBranches() {
        final class BranchCounters {
            var bodyEvaluations = 0
            var selectedValue = 0
            var setUseSecond: ((Bool) -> Void)?
        }

        struct TwoKeyPathView: View {
            @Environment(\.firstKey) var firstValue
            @Environment(\.secondKey) var secondValue
            @State var useSecond = false
            let counters: BranchCounters

            var body: some View {
                counters.bodyEvaluations += 1
                counters.selectedValue = useSecond ? secondValue : firstValue
                counters.setUseSecond = { newValue in
                    useSecond = newValue
                }
                return Color.clear
            }
        }

        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)
        let counters = BranchCounters()

        host.onInstantiateOutputs = { h in
            _ = h.makeRootView(TwoKeyPathView(counters: counters)) { value, inputs in
                TwoKeyPathView._makeView(view: value, inputs: inputs)
            }
        }
        host.instantiateIfNeeded()

        // 1. Initial evaluation reads firstKey (10).
        host.render(at: Time(seconds: 0.0)) { _ in }
        #expect(counters.bodyEvaluations == 1)
        #expect(counters.selectedValue == 10)

        // 2. Changing declared secondKey while inactive still invalidates body (EnvironmentBox updates before body).
        var env = EnvironmentValues()
        env.secondKey = 21
        host.setEnvironment(env)
        host.render(at: Time(seconds: 0.1)) { _ in }
        #expect(counters.bodyEvaluations == 2, "declared @Environment(\\.secondKey) invalidates body even when inactive")
        #expect(counters.selectedValue == 10)

        // 3. Switch @State to select secondKey: body sees 21.
        counters.setUseSecond?(true)
        host.render(at: Time(seconds: 0.2)) { _ in }
        #expect(counters.bodyEvaluations == 3)
        #expect(counters.selectedValue == 21)

        // 4. Change active secondKey to 22: body sees 22.
        env.secondKey = 22
        host.setEnvironment(env)
        host.render(at: Time(seconds: 0.3)) { _ in }
        #expect(counters.bodyEvaluations == 4)
        #expect(counters.selectedValue == 22)

        // 5. Changing no-longer-read declared firstKey still invalidates body.
        env.firstKey = 11
        host.setEnvironment(env)
        host.render(at: Time(seconds: 0.4)) { _ in }
        #expect(counters.bodyEvaluations == 5, "declared @Environment(\\.firstKey) still invalidates body after branch switch")
        #expect(counters.selectedValue == 22)
    }

    @Test
    func fullEnvironmentTracksUsedKeysAndPreservesSnapshotUntilUsedKeyChanges() {
        final class FullCounters {
            var bodyEvaluations = 0
            var selectedValue = 0
            var setUseSecond: ((Bool) -> Void)?
        }

        struct FullEnvView: View {
            @Environment(\.self) var env
            @State var useSecond = false
            let counters: FullCounters

            var body: some View {
                counters.bodyEvaluations += 1
                counters.selectedValue = useSecond ? env.secondKey : env.firstKey
                counters.setUseSecond = { newValue in
                    useSecond = newValue
                }
                return Color.clear
            }
        }

        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)
        let counters = FullCounters()

        host.onInstantiateOutputs = { h in
            _ = h.makeRootView(FullEnvView(counters: counters)) { value, inputs in
                FullEnvView._makeView(view: value, inputs: inputs)
            }
        }
        host.instantiateIfNeeded()

        // 1. Initial evaluation reads env.firstKey (10).
        host.render(at: Time(seconds: 0.0)) { _ in }
        #expect(counters.bodyEvaluations == 1)
        #expect(counters.selectedValue == 10)

        // 2. Change secondKey (20 -> 21) while unread: body must not reevaluate and snapshot is preserved.
        var env = EnvironmentValues()
        env.secondKey = 21
        host.setEnvironment(env)
        host.render(at: Time(seconds: 0.1)) { _ in }
        #expect(counters.bodyEvaluations == 1, "unread secondKey must not reevaluate @Environment(\\.self) body")
        #expect(counters.selectedValue == 10)

        // 3. Switch @State to select secondKey: body reads preserved snapshot (20) and registers secondKey.
        counters.setUseSecond?(true)
        host.render(at: Time(seconds: 0.2)) { _ in }
        #expect(counters.bodyEvaluations == 2)
        #expect(counters.selectedValue == 20)

        // 4. Change secondKey (21 -> 22): now secondKey is tracked, snapshot refreshes and body reads 22.
        env.secondKey = 22
        host.setEnvironment(env)
        host.render(at: Time(seconds: 0.3)) { _ in }
        #expect(counters.bodyEvaluations == 3)
        #expect(counters.selectedValue == 22)

        // 5. Change firstKey (10 -> 11) while no longer read: body must not reevaluate.
        env.firstKey = 11
        host.setEnvironment(env)
        host.render(at: Time(seconds: 0.4)) { _ in }
        #expect(counters.bodyEvaluations == 3, "no-longer-read firstKey must not reevaluate @Environment(\\.self) body")
        #expect(counters.selectedValue == 22)
    }
}
