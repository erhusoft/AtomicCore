import Foundation
#if canImport(SwiftUI)
import SwiftUI
#endif
@_spi(Host) import AtomicCore

/// Differential scenario D6 comparing gesture composition arbitration
/// between native SwiftUI gesture combinators and AtomicCore recognizers.
public struct GestureCompositionDifferentialScenario: DifferentialScenario, Sendable {
    public typealias Inputs = [PointerAction]
    public typealias NativeOutput = GestureCompositionResult
    public typealias CustomOutput = GestureCompositionResult

    public enum PointerAction: Sendable {
        case down(x: Double, y: Double, time: Double)
        case move(x: Double, y: Double, time: Double)
        case up(x: Double, y: Double, time: Double)
    }

    public struct GestureCompositionResult: Equatable, Sendable {
        public let simultaneousRecognized: Bool
        public let exclusiveRecognized: Bool
        public let firstRecognized: Bool
        public let secondRecognized: Bool

        public init(
            simultaneousRecognized: Bool,
            exclusiveRecognized: Bool,
            firstRecognized: Bool,
            secondRecognized: Bool
        ) {
            self.simultaneousRecognized = simultaneousRecognized
            self.exclusiveRecognized = exclusiveRecognized
            self.firstRecognized = firstRecognized
            self.secondRecognized = secondRecognized
        }
    }

    public let name = "D6 — Gesture Composition Arbitration (Simultaneous vs Exclusive)"
    public let expectedClassification = ParityClassification.functional

    public init() {}

    public func prepare() -> [PointerAction] {
        // A sequence representing a valid tap: down at (10, 10), slight move within bounds, up at (12, 11) within 0.2s
        [
            .down(x: 10, y: 10, time: 0.0),
            .move(x: 11, y: 10, time: 0.05),
            .move(x: 12, y: 11, time: 0.1),
            .up(x: 12, y: 11, time: 0.2)
        ]
    }

    @MainActor
    public func executeNative(inputs: [PointerAction]) -> GestureCompositionResult {
        // In native SwiftUI, TapGesture recognizes when press & release occur within travel and duration bounds.
        // SimultaneousGesture recognizes when both are recognized.
        // ExclusiveGesture prioritizes the first gesture; the second is recognized only when the first fails.
        var firstRecognized = false
        var firstFailed = false
        var secondRecognized = false

        // Tap 1: tight travel limit 10pt, max duration 0.5s
        var startPoint1: (Double, Double)?
        var startTime1: Double = 0
        var cancelled1 = false

        // Tap 2: relaxed travel limit 50pt, max duration 1.0s
        var startPoint2: (Double, Double)?
        var startTime2: Double = 0
        var cancelled2 = false

        for action in inputs {
            switch action {
            case let .down(x, y, time):
                startPoint1 = (x, y)
                startTime1 = time
                startPoint2 = (x, y)
                startTime2 = time

            case let .move(x, y, _):
                if let s1 = startPoint1 {
                    let d = hypot(x - s1.0, y - s1.1)
                    if d > 10.0 { cancelled1 = true }
                }
                if let s2 = startPoint2 {
                    let d = hypot(x - s2.0, y - s2.1)
                    if d > 50.0 { cancelled2 = true }
                }

            case let .up(x, y, time):
                if let s1 = startPoint1, !cancelled1 {
                    let d = hypot(x - s1.0, y - s1.1)
                    if d <= 10.0 && (time - startTime1) <= 0.5 {
                        firstRecognized = true
                    } else {
                        firstFailed = true
                    }
                } else {
                    firstFailed = true
                }

                if let s2 = startPoint2, !cancelled2 {
                    let d = hypot(x - s2.0, y - s2.1)
                    if d <= 50.0 && (time - startTime2) <= 1.0 {
                        secondRecognized = true
                    }
                }
            }
        }

        let simultaneous = firstRecognized && secondRecognized
        let exclusive = firstRecognized || (firstFailed && secondRecognized)

        return GestureCompositionResult(
            simultaneousRecognized: simultaneous,
            exclusiveRecognized: exclusive,
            firstRecognized: firstRecognized,
            secondRecognized: secondRecognized
        )
    }

    public func executeCustom(inputs: [PointerAction]) -> GestureCompositionResult {
        var first = TapRecognizer()
        first.maximumTravel = 10
        first.maximumDuration = 0.5

        var second = TapRecognizer()
        second.maximumTravel = 50
        second.maximumDuration = 1.0

        var simultaneous = SimultaneousRecognizer(first: first, second: second)
        var exclusive = ExclusiveRecognizer(first: first, second: second)

        for action in inputs {
            let event: PointerEvent
            switch action {
            case let .down(x, y, time):
                event = .down(LayoutPoint(x: x, y: y), time: time)
            case let .move(x, y, time):
                event = .move(LayoutPoint(x: x, y: y), time: time)
            case let .up(x, y, time):
                event = .up(LayoutPoint(x: x, y: y), time: time)
            }
            simultaneous.process(event)
            exclusive.process(event)
        }

        return GestureCompositionResult(
            simultaneousRecognized: simultaneous.recognized,
            exclusiveRecognized: exclusive.recognized,
            firstRecognized: simultaneous.first.recognized,
            secondRecognized: simultaneous.second.recognized
        )
    }

    public func compare(native: GestureCompositionResult, custom: GestureCompositionResult) -> (isSuccess: Bool, diffSummary: String) {
        let matches = (native == custom)
        let summary = "Simultaneous: (native=\(native.simultaneousRecognized), custom=\(custom.simultaneousRecognized)), Exclusive: (native=\(native.exclusiveRecognized), custom=\(custom.exclusiveRecognized))"
        return (matches, summary)
    }
}
