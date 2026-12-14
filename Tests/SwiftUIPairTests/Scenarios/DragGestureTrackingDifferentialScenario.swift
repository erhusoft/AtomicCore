import Foundation
#if canImport(SwiftUI)
import SwiftUI
#endif
@_spi(Host) import AtomicCore

/// Differential scenario D10 measuring the latency and calculation throughput
/// of a 1,000-event pointer drag stream.
public struct DragGestureTrackingDifferentialScenario: DifferentialScenario, Sendable {
    public struct DragEvent: Sendable {
        public let x: Double
        public let y: Double
        public let time: Double
    }

    public struct DragOutput: Equatable, Sendable {
        public let eventCount: Int
        public let totalTranslationX: Double
        public let totalTranslationY: Double
    }

    public let name = "D10 — Drag Event Stream Calculation (1,000 Moves)"
    public let expectedClassification = ParityClassification.exact

    public init() {}

    public func prepare() -> [DragEvent] {
        var events: [DragEvent] = []
        events.reserveCapacity(1000)
        for i in 0..<1000 {
            let angle = Double(i) * 0.05
            let r = Double(i) * 0.2
            events.append(DragEvent(x: 100.0 + r * cos(angle), y: 100.0 + r * sin(angle), time: Double(i) * 0.016))
        }
        return events
    }

    @MainActor
    public func executeNative(inputs: [DragEvent]) -> DragOutput {
        guard let first = inputs.first, let last = inputs.last else {
            return DragOutput(eventCount: 0, totalTranslationX: 0, totalTranslationY: 0)
        }

        var translationX: Double = 0
        var translationY: Double = 0

        // In native SwiftUI, DragGesture calculates translation = current.location - start.location
        let startX = first.x
        let startY = first.y
        for event in inputs {
            translationX = event.x - startX
            translationY = event.y - startY
        }

        return DragOutput(
            eventCount: inputs.count,
            totalTranslationX: translationX,
            totalTranslationY: translationY
        )
    }

    public func executeCustom(inputs: [DragEvent]) -> DragOutput {
        guard let first = inputs.first else {
            return DragOutput(eventCount: 0, totalTranslationX: 0, totalTranslationY: 0)
        }

        var translationX: Double = 0
        var translationY: Double = 0
        let start = LayoutPoint(x: first.x, y: first.y)

        for event in inputs {
            let current = LayoutPoint(x: event.x, y: event.y)
            let translation = LayoutSize(width: current.x - start.x, height: current.y - start.y)
            translationX = translation.width
            translationY = translation.height
        }

        return DragOutput(
            eventCount: inputs.count,
            totalTranslationX: translationX,
            totalTranslationY: translationY
        )
    }

    public func compare(native: DragOutput, custom: DragOutput) -> (isSuccess: Bool, diffSummary: String) {
        let match = native.eventCount == custom.eventCount &&
                    abs(native.totalTranslationX - custom.totalTranslationX) < 1e-5 &&
                    abs(native.totalTranslationY - custom.totalTranslationY) < 1e-5
        let summary = "Events: \(native.eventCount), Trans: (\(native.totalTranslationX), \(native.totalTranslationY)) vs (\(custom.totalTranslationX), \(custom.totalTranslationY))"
        return (match, summary)
    }
}
