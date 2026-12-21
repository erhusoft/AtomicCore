import Testing
import Foundation

@Suite("DifferentialParityPhase5Tests")
@MainActor
struct DifferentialParityPhase5Tests {

    // MARK: - D42: State & Selective Invalidation

    @MainActor
    @Test func executeSelectiveStateInvalidationDifferential() async throws {
        let scenario = SelectiveStateInvalidationDifferentialScenario()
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

        #expect(report.isSuccess, "Selective state invalidation evaluations and no-op handling must match Apple")
    }

    // MARK: - D43: View Reconstruction & Identity

    @MainActor
    @Test func executeViewReconstructionAndIdentityDifferential() async throws {
        let scenario = ViewReconstructionAndIdentityDifferentialScenario()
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

        #expect(report.isSuccess, "View reconstruction vs explicit id identity reset must match Apple")
    }

    // MARK: - D44: Layout State Update

    @MainActor
    @Test func executeLayoutStateUpdateDifferential() async throws {
        let scenario = LayoutStateUpdateDifferentialScenario()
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

        #expect(report.isSuccess, "Layout priority space allocation under state updates must match Apple")
    }

    // MARK: - D45: Visual Update Pipeline

    @MainActor
    @Test func executeVisualUpdatePipelineDifferential() async throws {
        let scenario = VisualUpdatePipelineDifferentialScenario()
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

        #expect(report.isSuccess, "Visual hierarchy updates vs unobserved mutations must match Apple")
    }

    // MARK: - D46: Transactions & Coalescing

    @MainActor
    @Test func executeTransactionCoalescingDifferential() async throws {
        let scenario = TransactionCoalescingDifferentialScenario()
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

        #expect(report.isSuccess, "Transaction coalescing and animation suppression must match Apple")
    }
}
