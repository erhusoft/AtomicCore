import Testing
@_spi(Host) @testable import SAGCore
import SwiftAttributeGraph

private struct CustomPOD: Equatable {
    var id: Int
    var extra: Int

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id
    }
}

private struct DoubleCompareKey: EnvironmentKey {
    static let defaultValue: Double = 0.0
}

private struct CustomPODCompareKey: EnvironmentKey {
    static let defaultValue = CustomPOD(id: 1, extra: 100)
}

private extension EnvironmentValues {
    var compareDouble: Double {
        get { self[DoubleCompareKey.self] }
        set { self[DoubleCompareKey.self] = newValue }
    }

    var compareCustomPOD: CustomPOD {
        get { self[CustomPODCompareKey.self] }
        set { self[CustomPODCompareKey.self] = newValue }
    }
}

@Suite("EnvironmentKeyPathComparisonTests", .serialized)
@MainActor
struct EnvironmentKeyPathComparisonTests {

    @Test
    func keyPathEnvironmentDoubleAndCustomPODMatchNativeColdVsWarmBehavior() {
        final class DoubleCounters {
            var bodyEvaluations = 0
            var observedBitPattern: UInt64 = 0
        }

        struct DoubleEnvView: View {
            @Environment(\.compareDouble) var value
            let counters: DoubleCounters

            var body: some View {
                counters.bodyEvaluations += 1
                counters.observedBitPattern = value.bitPattern
                return Color.clear
            }
        }

        let doubleGraph = Graph()
        let doubleHost = GraphHost(sharedGraph: doubleGraph)
        let doubleCounters = DoubleCounters()

        doubleHost.onInstantiateOutputs = { h in
            _ = h.makeRootView(DoubleEnvView(counters: doubleCounters)) { value, inputs in
                DoubleEnvView._makeView(view: value, inputs: inputs)
            }
        }
        doubleHost.instantiateIfNeeded()
        doubleHost.render(at: Time(seconds: 0.0)) { _ in }
        #expect(doubleCounters.bodyEvaluations == 1)
        #expect(doubleCounters.observedBitPattern == (0.0 as Double).bitPattern)

        // First equal-by-== write (0.0 -> -0.0): may be cold (evaluates body and exposes -0.0) or already
        // prewarmed by another test in the same process (skips body and preserves 0.0).
        var envDoubleCold = EnvironmentValues()
        envDoubleCold.compareDouble = -0.0
        doubleHost.setEnvironment(envDoubleCold)
        doubleHost.render(at: Time(seconds: 0.1)) { _ in }
        let afterFirstDoubleWrite = doubleCounters.bodyEvaluations
        let expectedDoubleBitPattern = afterFirstDoubleWrite == 2
            ? (-0.0 as Double).bitPattern
            : (0.0 as Double).bitPattern
        #expect(
            afterFirstDoubleWrite == 1 || afterFirstDoubleWrite == 2,
            "first 0.0 -> -0.0 write in @Environment(\\.compareDouble) may be cold or prewarmed"
        )
        #expect(doubleCounters.observedBitPattern == expectedDoubleBitPattern)

        // Warm equal-by-== write (-0.0 -> 0.0): native macOS 15.8.3 always skips body.
        var envDoubleWarm = EnvironmentValues()
        envDoubleWarm.compareDouble = 0.0
        doubleHost.setEnvironment(envDoubleWarm)
        doubleHost.render(at: Time(seconds: 0.2)) { _ in }
        #expect(doubleCounters.bodyEvaluations == afterFirstDoubleWrite, "warm -0.0 -> 0.0 must skip body")
        #expect(doubleCounters.observedBitPattern == expectedDoubleBitPattern)

        final class PODCounters {
            var bodyEvaluations = 0
            var observedExtra = 0
        }

        struct PODEnvView: View {
            @Environment(\.compareCustomPOD) var value
            let counters: PODCounters

            var body: some View {
                counters.bodyEvaluations += 1
                counters.observedExtra = value.extra
                return Color.clear
            }
        }

        let podGraph = Graph()
        let podHost = GraphHost(sharedGraph: podGraph)
        let podCounters = PODCounters()

        podHost.onInstantiateOutputs = { h in
            _ = h.makeRootView(PODEnvView(counters: podCounters)) { value, inputs in
                PODEnvView._makeView(view: value, inputs: inputs)
            }
        }
        podHost.instantiateIfNeeded()
        podHost.render(at: Time(seconds: 0.0)) { _ in }
        #expect(podCounters.bodyEvaluations == 1)
        #expect(podCounters.observedExtra == 100)

        // Cold equal-by-== write ((1, 100) -> (1, 200)): native macOS 15.8.3 executes body and exposes 200.
        var envPODCold = EnvironmentValues()
        envPODCold.compareCustomPOD = CustomPOD(id: 1, extra: 200)
        podHost.setEnvironment(envPODCold)
        podHost.render(at: Time(seconds: 0.1)) { _ in }
        #expect(podCounters.bodyEvaluations == 2, "cold CustomPOD (1,100) -> (1,200) in @Environment(\\.compareCustomPOD) must evaluate body")
        #expect(podCounters.observedExtra == 200)

        // Warm equal-by-== write ((1, 200) -> (1, 300)): native macOS 15.8.3 skips body.
        var envPODWarm = EnvironmentValues()
        envPODWarm.compareCustomPOD = CustomPOD(id: 1, extra: 300)
        podHost.setEnvironment(envPODWarm)
        podHost.render(at: Time(seconds: 0.2)) { _ in }
        #expect(podCounters.bodyEvaluations == 2, "warm CustomPOD (1,200) -> (1,300) must skip body")
        #expect(podCounters.observedExtra == 200)
    }
}
