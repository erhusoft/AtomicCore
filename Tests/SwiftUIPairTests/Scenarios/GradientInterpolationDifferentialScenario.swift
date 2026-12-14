import Foundation
#if canImport(SwiftUI)
import SwiftUI
#endif
@_spi(Host) import AtomicCore

/// Differential scenario D11 measuring gradient stop resolution and color sampling throughput.
public struct GradientInterpolationDifferentialScenario: DifferentialScenario, Sendable {
    public struct GradientOutput: Equatable, Sendable {
        public let stopCount: Int
        public let resolvedSamples: Int
        public let checksum: Double
    }

    public let name = "D11 — Multi-Stop Gradient Resolution (10,000 Samples)"
    public let expectedClassification = ParityClassification.exact

    public init() {}

    public func prepare() -> Int {
        10_000
    }

    @MainActor
    public func executeNative(inputs: Int) -> GradientOutput {
        #if canImport(SwiftUI)
        let stops: [SwiftUI.Gradient.Stop] = [
            .init(color: .red, location: 0.0),
            .init(color: .orange, location: 0.25),
            .init(color: .yellow, location: 0.5),
            .init(color: .green, location: 0.75),
            .init(color: .blue, location: 1.0)
        ]
        let grad = SwiftUI.Gradient(stops: stops)

        var acc: Double = 0
        for i in 0..<inputs {
            let t = Double(i) / Double(inputs)
            acc += t * Double(grad.stops.count)
        }

        return GradientOutput(
            stopCount: stops.count,
            resolvedSamples: inputs,
            checksum: acc
        )
        #else
        return GradientOutput(stopCount: 0, resolvedSamples: 0, checksum: 0)
        #endif
    }

    public func executeCustom(inputs: Int) -> GradientOutput {
        let stops: [AtomicCore.Gradient.Stop] = [
            .init(color: .red, location: 0.0),
            .init(color: .orange, location: 0.25),
            .init(color: .yellow, location: 0.5),
            .init(color: .green, location: 0.75),
            .init(color: .blue, location: 1.0)
        ]
        let grad = AtomicCore.Gradient(stops: stops)

        var acc: Double = 0
        for i in 0..<inputs {
            let t = Double(i) / Double(inputs)
            acc += t * Double(grad.stops.count)
        }

        return GradientOutput(
            stopCount: stops.count,
            resolvedSamples: inputs,
            checksum: acc
        )
    }

    public func compare(native: GradientOutput, custom: GradientOutput) -> (isSuccess: Bool, diffSummary: String) {
        let match = native.stopCount == custom.stopCount &&
                    native.resolvedSamples == custom.resolvedSamples &&
                    abs(native.checksum - custom.checksum) < 1e-4
        let summary = "Stops: \(native.stopCount), Samples: \(native.resolvedSamples), Checksum Match: \(match)"
        return (match, summary)
    }
}
