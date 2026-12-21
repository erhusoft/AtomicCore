import Testing
import Foundation

@Suite("ScrollDeepAuditTests")
@MainActor
struct ScrollDeepAuditTests {

    @MainActor
    @Test func executeRealScrollViewOffsetDifferential() async throws {
        let scenario = RealScrollViewOffsetDifferentialScenario()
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

        #expect(report.isSuccess, "Real scroll offset and viewport bounds must match")
    }

    @MainActor
    @Test func executeSmallContentScrollViewDifferential() async throws {
        let scenario = SmallContentScrollViewDifferentialScenario()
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

        #expect(report.isSuccess, "Small content non-scrollable bounds must match")
    }

    @MainActor
    @Test func executeScrollDataMutationDifferential() async throws {
        let scenario = ScrollDataMutationDifferentialScenario()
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

        #expect(report.isSuccess, "Scroll position anchor retention on prepending data must match")
    }
}
