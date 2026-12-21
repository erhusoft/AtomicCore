import Testing
import Foundation

@Suite("DifferentialParityPhase2Tests")
@MainActor
struct DifferentialParityPhase2Tests {

    @MainActor
    @Test func executeGridLayoutDifferential() async throws {
        let scenario = GridLayoutDifferentialScenario()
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

        #expect(report.isSuccess, "Grid layout 20x10 matrix calculation must meet differential criteria")
    }

    @MainActor
    @Test func executeDynamicLayoutSwitchingDifferential() async throws {
        let scenario = DynamicLayoutSwitchingDifferentialScenario()
        let report = DifferentialHarness.run(scenario: scenario, iterations: 5, warmupIterations: 1)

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

        #expect(report.isSuccess, "AnyLayout dynamic switching must meet functional parity")
    }

    @MainActor
    @Test func executeDragGestureTrackingDifferential() async throws {
        let scenario = DragGestureTrackingDifferentialScenario()
        let report = DifferentialHarness.run(scenario: scenario, iterations: 20, warmupIterations: 5)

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

        #expect(report.isSuccess, "Drag gesture event stream calculation must match exact translation")
    }

    @MainActor
    @Test func executeGradientInterpolationDifferential() async throws {
        let scenario = GradientInterpolationDifferentialScenario()
        let report = DifferentialHarness.run(scenario: scenario, iterations: 20, warmupIterations: 5)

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

        #expect(report.isSuccess, "Gradient stop resolution must match exact sample count and values")
    }
}
