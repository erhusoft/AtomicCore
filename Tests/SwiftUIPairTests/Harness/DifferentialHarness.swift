import Foundation

/// Classification of parity observed between native SwiftUI and custom SwiftUICore.
public enum ParityClassification: String, Sendable {
    case exact = "Exact Parity"
    case withTolerance = "Parity with Tolerance"
    case functional = "Functional Parity"
    case platformSpecific = "Platform Specific Adaptation"
    case unobservable = "Unobservable in Public API"
}

/// Execution benchmark and timings for a differential test scenario.
public struct DifferentialTimings: Sendable {
    public var warmupDuration: Duration
    public var nativeCalculation: Duration
    public var customCalculation: Duration
    public var iterations: Int

    public init(warmupDuration: Duration = .zero, nativeCalculation: Duration = .zero, customCalculation: Duration = .zero, iterations: Int = 1) {
        self.warmupDuration = warmupDuration
        self.nativeCalculation = nativeCalculation
        self.customCalculation = customCalculation
        self.iterations = iterations
    }
}

/// Report containing outputs, diffs, metrics, and conclusion of a differential scenario.
public struct DifferentialReport<NativeOutput: Sendable, CustomOutput: Sendable>: Sendable {
    public let scenarioName: String
    public let classification: ParityClassification
    public let nativeResult: NativeOutput
    public let customResult: CustomOutput
    public let diffSummary: String
    public let isSuccess: Bool
    public let timings: DifferentialTimings
    public let limitations: String

    public init(
        scenarioName: String,
        classification: ParityClassification,
        nativeResult: NativeOutput,
        customResult: CustomOutput,
        diffSummary: String,
        isSuccess: Bool,
        timings: DifferentialTimings,
        limitations: String = ""
    ) {
        self.scenarioName = scenarioName
        self.classification = classification
        self.nativeResult = nativeResult
        self.customResult = customResult
        self.diffSummary = diffSummary
        self.isSuccess = isSuccess
        self.timings = timings
        self.limitations = limitations
    }
}

/// Protocol defining a reproducible differential scenario between Native SwiftUI and Custom SwiftUICore.
@MainActor
public protocol DifferentialScenario {
    associatedtype Inputs: Sendable
    associatedtype NativeOutput: Sendable
    associatedtype CustomOutput: Sendable

    var name: String { get }
    var expectedClassification: ParityClassification { get }

    func prepare() -> Inputs
    func executeNative(inputs: Inputs) -> NativeOutput
    func executeCustom(inputs: Inputs) -> CustomOutput
    func compare(native: NativeOutput, custom: CustomOutput) -> (isSuccess: Bool, diffSummary: String)
}

/// Differential harness runner with warmup, multi-iteration averaging, and error tracking.
public enum DifferentialHarness {
    @MainActor
    public static func run<S: DifferentialScenario>(
        scenario: S,
        iterations: Int = 10,
        warmupIterations: Int = 2
    ) -> DifferentialReport<S.NativeOutput, S.CustomOutput> {
        let clock = ContinuousClock()

        // 1. Warmup
        let warmupStart = clock.now
        for _ in 0..<warmupIterations {
            let inputs = scenario.prepare()
            _ = scenario.executeNative(inputs: inputs)
            _ = scenario.executeCustom(inputs: inputs)
        }
        let warmupDuration = clock.now - warmupStart

        // 2. Measure Native
        let nativeInputs = scenario.prepare()
        let nativeStart = clock.now
        var nativeResult: S.NativeOutput?
        for _ in 0..<iterations {
            nativeResult = scenario.executeNative(inputs: nativeInputs)
        }
        let nativeDuration = (clock.now - nativeStart) / iterations

        // 3. Measure Custom
        let customInputs = scenario.prepare()
        let customStart = clock.now
        var customResult: S.CustomOutput?
        for _ in 0..<iterations {
            customResult = scenario.executeCustom(inputs: customInputs)
        }
        let customDuration = (clock.now - customStart) / iterations

        guard let nRes = nativeResult, let cRes = customResult else {
            fatalError("Execution failed to produce outputs")
        }

        // 4. Compare with oracle
        let (isSuccess, diffSummary) = scenario.compare(native: nRes, custom: cRes)

        let timings = DifferentialTimings(
            warmupDuration: warmupDuration,
            nativeCalculation: nativeDuration,
            customCalculation: customDuration,
            iterations: iterations
        )

        return DifferentialReport(
            scenarioName: scenario.name,
            classification: scenario.expectedClassification,
            nativeResult: nRes,
            customResult: cRes,
            diffSummary: diffSummary,
            isSuccess: isSuccess,
            timings: timings
        )
    }
}
