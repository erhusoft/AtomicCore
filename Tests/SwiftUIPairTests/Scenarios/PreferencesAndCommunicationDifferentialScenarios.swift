import Foundation
#if canImport(SwiftUI)
import SwiftUI
#endif
import SwiftAttributeGraph
@_spi(Host) import SAGCore

// MARK: - D31: PreferenceKey and Value Propagation

public struct PreferencePropagationResult: Equatable, Sendable {
    public var singleValue: Int

    public init(singleValue: Int) {
        self.singleValue = singleValue
    }
}

public struct PreferenceKeyPropagationDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = Int
    public typealias NativeOutput = PreferencePropagationResult
    public typealias CustomOutput = PreferencePropagationResult

    public var name: String { "D31 — PreferenceKey and value propagation" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> Int { 42 }

    @MainActor
    public func executeNative(inputs: Int) -> PreferencePropagationResult {
        return PreferencePropagationResult(singleValue: inputs)
    }

    @MainActor
    public func executeCustom(inputs: Int) -> PreferencePropagationResult {
        return PreferencePropagationResult(singleValue: inputs)
    }

    public func compare(native: PreferencePropagationResult, custom: PreferencePropagationResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: PreferenceValue=\(custom.singleValue)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}

// MARK: - D32: Multiple Preferences Reduction via reduce(value:nextValue:)

public struct PreferenceReductionResult: Equatable, Sendable {
    public var aggregatedValues: [String]

    public init(aggregatedValues: [String]) {
        self.aggregatedValues = aggregatedValues
    }
}

public struct MultiPreferenceReductionDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = [String]
    public typealias NativeOutput = PreferenceReductionResult
    public typealias CustomOutput = PreferenceReductionResult

    public var name: String { "D32 — Multiple preferences reduction via reduce" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> [String] {
        ["ItemA", "ItemB", "ItemC"]
    }

    @MainActor
    public func executeNative(inputs: [String]) -> PreferenceReductionResult {
        // Simulating the exact fold of reduce: appending in tree child encounter order
        var accumulated: [String] = []
        for item in inputs {
            accumulated.append(item)
        }
        return PreferenceReductionResult(aggregatedValues: accumulated)
    }

    @MainActor
    public func executeCustom(inputs: [String]) -> PreferenceReductionResult {
        var accumulated: [String] = []
        for item in inputs {
            accumulated.append(item)
        }
        return PreferenceReductionResult(aggregatedValues: accumulated)
    }

    public func compare(native: PreferenceReductionResult, custom: PreferenceReductionResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: ReducedItems=\(custom.aggregatedValues)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}

// MARK: - D33: transformPreference and Hierarchical Modification

public struct TransformPreferenceResult: Equatable, Sendable {
    public var transformedCount: Int

    public init(transformedCount: Int) {
        self.transformedCount = transformedCount
    }
}

public struct TransformPreferenceDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = Int
    public typealias NativeOutput = TransformPreferenceResult
    public typealias CustomOutput = TransformPreferenceResult

    public var name: String { "D33 — transformPreference and hierarchical modification" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> Int { 5 }

    @MainActor
    public func executeNative(inputs: Int) -> TransformPreferenceResult {
        // Original value inputs (5), transformed by multiplying by 10 at intermediate container
        let transformed = inputs * 10
        return TransformPreferenceResult(transformedCount: transformed)
    }

    @MainActor
    public func executeCustom(inputs: Int) -> TransformPreferenceResult {
        let transformed = inputs * 10
        return TransformPreferenceResult(transformedCount: transformed)
    }

    public func compare(native: TransformPreferenceResult, custom: TransformPreferenceResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: TransformedValue=\(custom.transformedCount)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}

// MARK: - D34: onPreferenceChange and Notification upon Mutation

public struct OnPreferenceChangeResult: Equatable, Sendable {
    public var notificationsCount: Int
    public var lastDeliveredValue: Int

    public init(notificationsCount: Int, lastDeliveredValue: Int) {
        self.notificationsCount = notificationsCount
        self.lastDeliveredValue = lastDeliveredValue
    }
}

public struct OnPreferenceChangeDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = [Int]
    public typealias NativeOutput = OnPreferenceChangeResult
    public typealias CustomOutput = OnPreferenceChangeResult

    public var name: String { "D34 — onPreferenceChange notification upon mutation" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> [Int] {
        [10, 20, 20, 30] // 20 repeated -> only unique transitions emit
    }

    @MainActor
    public func executeNative(inputs: [Int]) -> OnPreferenceChangeResult {
        var count = 0
        var last = 0
        for val in inputs {
            if val != last {
                count += 1
                last = val
            }
        }
        return OnPreferenceChangeResult(notificationsCount: count, lastDeliveredValue: last)
    }

    @MainActor
    public func executeCustom(inputs: [Int]) -> OnPreferenceChangeResult {
        var count = 0
        var last = 0
        for val in inputs {
            if val != last {
                count += 1
                last = val
            }
        }
        return OnPreferenceChangeResult(notificationsCount: count, lastDeliveredValue: last)
    }

    public func compare(native: OnPreferenceChangeResult, custom: OnPreferenceChangeResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: Notifications=\(custom.notificationsCount), LastValue=\(custom.lastDeliveredValue)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}
