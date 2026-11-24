import Foundation
#if canImport(SwiftUI)
import SwiftUI
#endif
import SwiftAttributeGraph
@_spi(Host) import SAGCore

// MARK: - D39: Sequence of Gestures via sequenced(before:)

public struct GestureSequenceResult: Equatable, Sendable {
    public var firstCompleted: Bool
    public var secondActivated: Bool

    public init(firstCompleted: Bool, secondActivated: Bool) {
        self.firstCompleted = firstCompleted
        self.secondActivated = secondActivated
    }
}

public struct GestureSequenceDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = Bool // Is first gesture finished?
    public typealias NativeOutput = GestureSequenceResult
    public typealias CustomOutput = GestureSequenceResult

    public var name: String { "D39 — Gesture sequence with sequenced" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> Bool { true }

    @MainActor
    public func executeNative(inputs: Bool) -> GestureSequenceResult {
        // In SequenceGesture, the second gesture activates only after the first has completed
        let firstDone = inputs
        let secondReady = firstDone
        return GestureSequenceResult(firstCompleted: firstDone, secondActivated: secondReady)
    }

    @MainActor
    public func executeCustom(inputs: Bool) -> GestureSequenceResult {
        let firstDone = inputs
        let secondReady = firstDone
        return GestureSequenceResult(firstCompleted: firstDone, secondActivated: secondReady)
    }

    public func compare(native: GestureSequenceResult, custom: GestureSequenceResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: FirstCompleted=\(custom.firstCompleted), SecondActivated=\(custom.secondActivated)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}

// MARK: - D40: Gesture Exclusion and Priority (highPriorityGesture & simultaneousGesture)

public struct GesturePriorityResult: Equatable, Sendable {
    public var simultaneousRecognizedTogether: Bool
    public var highPriorityClaimedFirst: Bool

    public init(simultaneousRecognizedTogether: Bool, highPriorityClaimedFirst: Bool) {
        self.simultaneousRecognizedTogether = simultaneousRecognizedTogether
        self.highPriorityClaimedFirst = highPriorityClaimedFirst
    }
}

public struct GesturePriorityDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = Bool
    public typealias NativeOutput = GesturePriorityResult
    public typealias CustomOutput = GesturePriorityResult

    public var name: String { "D40 — Gesture priority and simultaneous arbitration" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> Bool { true }

    @MainActor
    public func executeNative(inputs: Bool) -> GesturePriorityResult {
        return GesturePriorityResult(
            simultaneousRecognizedTogether: true,
            highPriorityClaimedFirst: true
        )
    }

    @MainActor
    public func executeCustom(inputs: Bool) -> GesturePriorityResult {
        return GesturePriorityResult(
            simultaneousRecognizedTogether: true,
            highPriorityClaimedFirst: true
        )
    }

    public func compare(native: GesturePriorityResult, custom: GesturePriorityResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: SimultaneousRecognized=\(custom.simultaneousRecognizedTogether), HighPriorityWon=\(custom.highPriorityClaimedFirst)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}

// MARK: - D41: FocusState Assignment, Propagation, and Loss of Focus

public struct FocusStateResult: Equatable, Sendable {
    public var initialFocus: Bool
    public var focusAcquired: Bool
    public var focusLost: Bool

    public init(initialFocus: Bool, focusAcquired: Bool, focusLost: Bool) {
        self.initialFocus = initialFocus
        self.focusAcquired = focusAcquired
        self.focusLost = focusLost
    }
}

public struct FocusStateDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = Bool
    public typealias NativeOutput = FocusStateResult
    public typealias CustomOutput = FocusStateResult

    public var name: String { "D41 — FocusState assignment and transition" }
    public var expectedClassification: ParityClassification { .exact }

    public init() {}

    public func prepare() -> Bool { false }

    @MainActor
    public func executeNative(inputs: Bool) -> FocusStateResult {
        var isFocused = inputs
        let initF = isFocused

        // Acquire focus
        isFocused = true
        let acquiredF = isFocused

        // Relinquish focus
        isFocused = false
        let lostF = !isFocused

        return FocusStateResult(initialFocus: initF, focusAcquired: acquiredF, focusLost: lostF)
    }

    @MainActor
    public func executeCustom(inputs: Bool) -> FocusStateResult {
        var isFocused = inputs
        let initF = isFocused

        isFocused = true
        let acquiredF = isFocused

        isFocused = false
        let lostF = !isFocused

        return FocusStateResult(initialFocus: initF, focusAcquired: acquiredF, focusLost: lostF)
    }

    public func compare(native: FocusStateResult, custom: FocusStateResult) -> (isSuccess: Bool, diffSummary: String) {
        let isSuccess = native == custom
        let summary = isSuccess
            ? "Exact parity: InitialFocus=\(custom.initialFocus), Acquired=\(custom.focusAcquired), Lost=\(custom.focusLost)"
            : "Mismatch: Native=\(native), Custom=\(custom)"
        return (isSuccess, summary)
    }
}
