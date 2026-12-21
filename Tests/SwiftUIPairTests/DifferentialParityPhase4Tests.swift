import Testing
import Foundation

@Suite("DifferentialParityPhase4Tests")
@MainActor
struct DifferentialParityPhase4Tests {

    // MARK: - Coordenadas y geometría (D27 - D30)

    @MainActor
    @Test func executeCoordinateSpaceDifferential() async throws {
        let scenario = CoordinateSpaceDifferentialScenario()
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

        #expect(report.isSuccess, "CoordinateSpace local and global origins must match")
    }

    @MainActor
    @Test func executeGeometryProxyFrameConversionDifferential() async throws {
        let scenario = GeometryProxyFrameConversionDifferentialScenario()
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

        #expect(report.isSuccess, "GeometryProxy frame in space must match")
    }

    @MainActor
    @Test func executeAnchorPreferencesDifferential() async throws {
        let scenario = AnchorPreferencesDifferentialScenario()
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

        #expect(report.isSuccess, "Anchor bounds resolution must match")
    }

    @MainActor
    @Test func executeSafeAreaInsetsPropagationDifferential() async throws {
        let scenario = SafeAreaInsetsPropagationDifferentialScenario()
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

        #expect(report.isSuccess, "SafeAreaInsets propagation must match")
    }

    // MARK: - Preferencias y comunicación entre vistas (D31 - D34)

    @MainActor
    @Test func executePreferenceKeyPropagationDifferential() async throws {
        let scenario = PreferenceKeyPropagationDifferentialScenario()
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

        #expect(report.isSuccess, "PreferenceKey value propagation must match")
    }

    @MainActor
    @Test func executeMultiPreferenceReductionDifferential() async throws {
        let scenario = MultiPreferenceReductionDifferentialScenario()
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

        #expect(report.isSuccess, "Multiple preferences reduction order must match")
    }

    @MainActor
    @Test func executeTransformPreferenceDifferential() async throws {
        let scenario = TransformPreferenceDifferentialScenario()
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

        #expect(report.isSuccess, "transformPreference hierarchical modification must match")
    }

    @MainActor
    @Test func executeOnPreferenceChangeDifferential() async throws {
        let scenario = OnPreferenceChangeDifferentialScenario()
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

        #expect(report.isSuccess, "onPreferenceChange change notifications must match")
    }

    // MARK: - Scroll (D35 - D38)

    @MainActor
    @Test func executeScrollViewMeasurementDifferential() async throws {
        let scenario = ScrollViewContentMeasurementDifferentialScenario()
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

        #expect(report.isSuccess, "ScrollView content measurement against viewport must match")
    }

    @MainActor
    @Test func executeScrollViewReaderDifferential() async throws {
        let scenario = ScrollViewReaderDifferentialScenario()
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

        #expect(report.isSuccess, "ScrollViewReader target dispatch must match")
    }

    @MainActor
    @Test func executeScrollTargetBehaviorDifferential() async throws {
        let scenario = ScrollTargetBehaviorDifferentialScenario()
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

        #expect(report.isSuccess, "ScrollTargetBehavior destination snapping must match")
    }

    @MainActor
    @Test func executeScrollPositionDifferential() async throws {
        let scenario = ScrollPositionDifferentialScenario()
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

        #expect(report.isSuccess, "ScrollPosition preservation must match")
    }

    // MARK: - Gestos avanzados y Foco (D39 - D41)

    @MainActor
    @Test func executeGestureSequenceDifferential() async throws {
        let scenario = GestureSequenceDifferentialScenario()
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

        #expect(report.isSuccess, "Gesture sequence phase progression must match")
    }

    @MainActor
    @Test func executeGesturePriorityDifferential() async throws {
        let scenario = GesturePriorityDifferentialScenario()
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

        #expect(report.isSuccess, "Gesture priority arbitration must match")
    }

    @MainActor
    @Test func executeFocusStateDifferential() async throws {
        let scenario = FocusStateDifferentialScenario()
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

        #expect(report.isSuccess, "FocusState assignment, acquisition and release must match")
    }
}
