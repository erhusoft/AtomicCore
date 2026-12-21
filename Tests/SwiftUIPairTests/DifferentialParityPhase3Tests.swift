import Testing
import Foundation

@Suite("DifferentialParityPhase3Tests")
@MainActor
struct DifferentialParityPhase3Tests {

    // MARK: - Estado y ciclo de vida (D12 - D16)

    @MainActor
    @Test func executeStatePersistenceDifferential() async throws {
        let scenario = StatePersistenceDifferentialScenario()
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

        #expect(report.isSuccess, "State persistence across reconstruction must match")
    }

    @MainActor
    @Test func executeStateObjectLifecycleDifferential() async throws {
        let scenario = StateObjectLifecycleDifferentialScenario()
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

        #expect(report.isSuccess, "StateObject single-allocation lifecycle must match")
    }

    @MainActor
    @Test func executeBindingPropagationDifferential() async throws {
        let scenario = BindingPropagationDifferentialScenario()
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

        #expect(report.isSuccess, "Binding mutation propagation must match")
    }

    @MainActor
    @Test func executeEnvironmentPrecedenceDifferential() async throws {
        let scenario = EnvironmentOverridePrecedenceDifferentialScenario()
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

        #expect(report.isSuccess, "Environment hierarchical precedence must match")
    }

    @MainActor
    @Test func executeViewIdentityAndIDDifferential() async throws {
        let scenario = ViewIdentityAndIDDifferentialScenario()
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

        #expect(report.isSuccess, "View identity and .id() recreation must match")
    }

    // MARK: - Composición de vistas (D17 - D19)

    @MainActor
    @Test func executeNestedConditionalDependenciesDifferential() async throws {
        let scenario = NestedConditionalDependenciesDifferentialScenario()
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

        #expect(report.isSuccess, "Nested conditional branch evaluations and cuts must match")
    }

    @MainActor
    @Test func executeAnyViewTypeReplacementDifferential() async throws {
        let scenario = AnyViewTypeReplacementDifferentialScenario()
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

        #expect(report.isSuccess, "AnyView type replacement behavior must match")
    }

    @MainActor
    @Test func executeTupleAndVariadicContentDifferential() async throws {
        let scenario = TupleAndVariadicContentDifferentialScenario()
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

        #expect(report.isSuccess, "TupleView and variadic children decomposition must match")
    }

    // MARK: - Layout (D20 - D23)

    @MainActor
    @Test func executeGeometryReaderProposalsDifferential() async throws {
        let scenario = GeometryReaderProposalsDifferentialScenario()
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

        #expect(report.isSuccess, "GeometryReader proposals must match")
    }

    @MainActor
    @Test func executeCustomLayoutMeasurementDifferential() async throws {
        let scenario = CustomLayoutMeasurementDifferentialScenario()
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

        #expect(report.isSuccess, "Custom layout measurement must match")
    }

    @MainActor
    @Test func executeViewThatFitsSelectionDifferential() async throws {
        let scenario = ViewThatFitsSelectionDifferentialScenario()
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

        #expect(report.isSuccess, "ViewThatFits child selection must match")
    }

    @MainActor
    @Test func executeLayoutPriorityConflictsDifferential() async throws {
        let scenario = LayoutPriorityConflictsDifferentialScenario()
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

        #expect(report.isSuccess, "Layout priority conflict resolution must match")
    }

    // MARK: - Modificadores y Renderizado (D24 - D26)

    @MainActor
    @Test func executeOverlayAndBackgroundSizingDifferential() async throws {
        let scenario = OverlayAndBackgroundSizingDifferentialScenario()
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

        #expect(report.isSuccess, "Overlay and background sizing isolation must match")
    }

    @MainActor
    @Test func executeTransactionPropagationDifferential() async throws {
        let scenario = TransactionPropagationDifferentialScenario()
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

        #expect(report.isSuccess, "Transaction animation suppression must match")
    }

    @MainActor
    @Test func executeShapeStyleRenderingPipelineDifferential() async throws {
        let scenario = ShapeStyleRenderingPipelineDifferentialScenario()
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

        #expect(report.isSuccess, "ShapeStyle rendering pipeline resolution must match")
    }
}
