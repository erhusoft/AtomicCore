import Foundation
@_spi(Host) import SAGCore
import SwiftAttributeGraph

private enum ArrayEnvKey: EnvironmentKey {
    static let defaultValue: [Int] = [1, 2, 3]
}

private extension EnvironmentValues {
    var testArray: [Int] {
        get { self[ArrayEnvKey.self] }
        set { self[ArrayEnvKey.self] = newValue }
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

@MainActor
private func runColdControl() -> Int32 {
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

    let beforeState = counters.bodyEvaluations
    counters.setState?(makeFreshArray(3))
    host.render(at: Time(seconds: 0.1)) { _ in }
    let stateEvaluations = counters.bodyEvaluations - beforeState

    print("SCENARIO=cold-control initialBody=\(beforeState) stateEvaluations=\(stateEvaluations)")
    return (beforeState == 1 && stateEvaluations == 1) ? 0 : 1
}

@MainActor
private func runEnvWarm() -> Int32 {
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
    let initialBody = counters.bodyEvaluations

    let beforeEnv = counters.bodyEvaluations
    var updatedEnv = EnvironmentValues()
    updatedEnv.testArray = makeFreshArray(4)
    host.setEnvironment(updatedEnv)
    host.render(at: Time(seconds: 0.1)) { _ in }
    let envEvaluations = counters.bodyEvaluations - beforeEnv

    let beforeState = counters.bodyEvaluations
    counters.setState?(makeFreshArray(3))
    host.render(at: Time(seconds: 0.2)) { _ in }
    let stateEvaluations = counters.bodyEvaluations - beforeState

    print("SCENARIO=env-warm initialBody=\(initialBody) envEvaluations=\(envEvaluations) lastEnv=\(counters.lastEnv) stateEvaluations=\(stateEvaluations)")
    return (initialBody == 1 && envEvaluations == 1 && counters.lastEnv == [1, 2, 4] && stateEvaluations == 0) ? 0 : 1
}

let scenario = CommandLine.arguments.dropFirst().first ?? ""
switch scenario {
case "cold-control":
    exit(runColdControl())
case "env-warm":
    exit(runEnvWarm())
default:
    fputs("Usage: EnvironmentStateWarmingProbe <cold-control|env-warm>\n", stderr)
    exit(2)
}
