import Testing
import Foundation

@Suite("DifferentialParityPhase1Tests")
@MainActor
struct DifferentialParityPhase1Tests {

    @MainActor
    @Test func executePrioritizedStackDifferential() async throws {
        let scenario = PrioritizedStackDifferentialScenario(tolerance: 1.0)
        let report = DifferentialHarness.run(scenario: scenario, iterations: 10, warmupIterations: 2)

        print("""
        ===============================================================
        DIFFERENTIAL REPORT: \(report.scenarioName)
        Classification: \(report.classification.rawValue)
        Success: \(report.isSuccess)
        Native Duration (avg): \(report.timings.nativeCalculation)
        Custom Duration (avg): \(report.timings.customCalculation)
        Summary:
        \(report.diffSummary)
        ===============================================================
        """)

        #expect(report.isSuccess, "Prioritized stack layout must meet differential tolerance criteria")
    }

    @MainActor
    @Test func executeEnvironmentPropagationDifferential() async throws {
        let scenario = EnvironmentPropagationDifferentialScenario()
        let report = DifferentialHarness.run(scenario: scenario, iterations: 10, warmupIterations: 2)

        print("""
        ===============================================================
        DIFFERENTIAL REPORT: \(report.scenarioName)
        Classification: \(report.classification.rawValue)
        Success: \(report.isSuccess)
        Native Duration (avg): \(report.timings.nativeCalculation)
        Custom Duration (avg): \(report.timings.customCalculation)
        Summary:
        \(report.diffSummary)
        ===============================================================
        """)

        #expect(report.isSuccess, "Environment propagation must match exact criteria")
    }

    @MainActor
    @Test func executeForEachLifecycleDifferential() async throws {
        let scenario = ForEachLifecycleDifferentialScenario()
        let report = DifferentialHarness.run(scenario: scenario, iterations: 10, warmupIterations: 2)

        print("""
        ===============================================================
        DIFFERENTIAL REPORT: \(report.scenarioName)
        Classification: \(report.classification.rawValue)
        Success: \(report.isSuccess)
        Native Duration (avg): \(report.timings.nativeCalculation)
        Custom Duration (avg): \(report.timings.customCalculation)
        Summary:
        \(report.diffSummary)
        ===============================================================
        """)

        #expect(report.isSuccess, "ForEach lifecycle and identity must match differential criteria")
    }

    @MainActor
    @Test func executeConditionalBranchDifferential() async throws {
        let scenario = ConditionalBranchDifferentialScenario()
        let report = DifferentialHarness.run(scenario: scenario, iterations: 10, warmupIterations: 2)

        print("""
        ===============================================================
        DIFFERENTIAL REPORT: \(report.scenarioName)
        Classification: \(report.classification.rawValue)
        Success: \(report.isSuccess)
        Native Duration (avg): \(report.timings.nativeCalculation)
        Custom Duration (avg): \(report.timings.customCalculation)
        Summary:
        \(report.diffSummary)
        ===============================================================
        """)

        #expect(report.isSuccess, "Conditional branch evaluation must match exact branch cutting criteria")
    }

    @MainActor
    @Test func executeSpringInterruptionDifferential() async throws {
        let scenario = SpringInterruptionDifferentialScenario(tolerance: 2.0)
        let report = DifferentialHarness.run(scenario: scenario, iterations: 10, warmupIterations: 2)

        print("""
        ===============================================================
        DIFFERENTIAL REPORT: \(report.scenarioName)
        Classification: \(report.classification.rawValue)
        Success: \(report.isSuccess)
        Native Duration (avg): \(report.timings.nativeCalculation)
        Custom Duration (avg): \(report.timings.customCalculation)
        Summary:
        \(report.diffSummary)
        ===============================================================
        """)

        #expect(report.isSuccess, "Spring interruption must preserve velocity continuity and meet analytical bounds")
    }

    @MainActor
    @Test func executeGestureCompositionDifferential() async throws {
        let scenario = GestureCompositionDifferentialScenario()
        let report = DifferentialHarness.run(scenario: scenario, iterations: 10, warmupIterations: 2)

        print("""
        ===============================================================
        DIFFERENTIAL REPORT: \(report.scenarioName)
        Classification: \(report.classification.rawValue)
        Success: \(report.isSuccess)
        Native Duration (avg): \(report.timings.nativeCalculation)
        Custom Duration (avg): \(report.timings.customCalculation)
        Summary:
        \(report.diffSummary)
        ===============================================================
        """)

        #expect(report.isSuccess, "Gesture composition arbitration must meet functional parity")
    }

    @MainActor
    @Test func executeTextStylingDifferential() async throws {
        let scenario = TextStylingDifferentialScenario()
        let report = DifferentialHarness.run(scenario: scenario, iterations: 10, warmupIterations: 2)

        print("""
        ===============================================================
        DIFFERENTIAL REPORT: \(report.scenarioName)
        Classification: \(report.classification.rawValue)
        Success: \(report.isSuccess)
        Native Duration (avg): \(report.timings.nativeCalculation)
        Custom Duration (avg): \(report.timings.customCalculation)
        Summary:
        \(report.diffSummary)
        ===============================================================
        """)

        #expect(report.isSuccess, "Text concatenation and styling semantics must match differential criteria")
    }
}
