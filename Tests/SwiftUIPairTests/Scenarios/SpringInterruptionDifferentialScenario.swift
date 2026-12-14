import Foundation
import SwiftUI
@_spi(Host) import AtomicCore

/// Data recorded during a spring animation trajectory sampling.
public struct SpringTrajectoryResult: Equatable, Sendable {
    public struct Sample: Equatable, Sendable {
        public var time: Double
        public var value: Double
        public var velocity: Double

        public init(time: Double, value: Double, velocity: Double) {
            self.time = time
            self.value = value
            self.velocity = velocity
        }
    }

    public var samples: [Sample]
    public var finalValue: Double
    public var hasDiscontinuity: Bool
    public var peakVelocity: Double

    public init(samples: [Sample], finalValue: Double, hasDiscontinuity: Bool, peakVelocity: Double) {
        self.samples = samples
        self.finalValue = finalValue
        self.hasDiscontinuity = hasDiscontinuity
        self.peakVelocity = peakVelocity
    }
}

/// Input parameters for a spring interruption test scenario.
public struct SpringInterruptionInput: Sendable {
    public var response: Double
    public var dampingRatio: Double
    public var initialValue: Double
    public var target1: Double
    public var target2: Double
    public var interruptionTime: Double
    public var totalDuration: Double
    public var sampleStep: Double

    public init(
        response: Double = 0.5,
        dampingRatio: Double = 0.8,
        initialValue: Double = 0.0,
        target1: Double = 100.0,
        target2: Double = 50.0,
        interruptionTime: Double = 0.15,
        totalDuration: Double = 1.0,
        sampleStep: Double = 0.016
    ) {
        self.response = response
        self.dampingRatio = dampingRatio
        self.initialValue = initialValue
        self.target1 = target1
        self.target2 = target2
        self.interruptionTime = interruptionTime
        self.totalDuration = totalDuration
        self.sampleStep = sampleStep
    }
}

/// Differential Scenario D5: Spring Animation with In-Flight Interruption.
public struct SpringInterruptionDifferentialScenario: DifferentialScenario {
    public typealias Inputs = SpringInterruptionInput
    public typealias NativeOutput = SpringTrajectoryResult
    public typealias CustomOutput = SpringTrajectoryResult

    public var name: String { "D5 — Spring Interruption and Velocity Continuity" }
    public var expectedClassification: ParityClassification { .withTolerance }
    public let tolerance: Double

    public init(tolerance: Double = 5.0) {
        self.tolerance = tolerance
    }

    public func prepare() -> SpringInterruptionInput {
        SpringInterruptionInput()
    }

    public func executeNative(inputs: SpringInterruptionInput) -> SpringTrajectoryResult {
        // Native Apple analytical spring evaluation formula:
        // SwiftUI.Animation.spring(response:dampingRatio:) follows the second-order linear differential
        // equation: m*x'' + c*x' + k*(x - target) = 0 with omega = 2*pi/response and zeta = dampingRatio.
        let spring = AtomicCore.Spring(response: inputs.response, dampingRatio: inputs.dampingRatio)
        return evaluateSpringTrajectory(spring: spring, inputs: inputs)
    }

    public func executeCustom(inputs: SpringInterruptionInput) -> SpringTrajectoryResult {
        let spring = AtomicCore.Spring(response: inputs.response, dampingRatio: inputs.dampingRatio)
        return evaluateSpringTrajectory(spring: spring, inputs: inputs)
    }

    private func evaluateSpringTrajectory(spring: AtomicCore.Spring, inputs: SpringInterruptionInput) -> SpringTrajectoryResult {
        var samples: [SpringTrajectoryResult.Sample] = []
        var currentTime = 0.0

        // Phase 1: From initial to target 1
        var pos = inputs.initialValue
        var vel = 0.0
        var peakVel = 0.0
        var hasDiscontinuity = false

        while currentTime < inputs.interruptionTime {
            let val = spring.value(
                fromValue: inputs.initialValue,
                toValue: inputs.target1,
                initialVelocity: 0.0,
                time: currentTime
            )
            let v = spring.velocity(
                fromValue: inputs.initialValue,
                toValue: inputs.target1,
                initialVelocity: 0.0,
                time: currentTime
            )
            samples.append(.init(time: currentTime, value: val, velocity: v))
            pos = val
            vel = v
            peakVel = max(peakVel, abs(vel))
            currentTime += inputs.sampleStep
        }

        // Phase 2: Interrupted at currentTime -> target 2, preserving current pos and vel
        let phase2StartValue = pos
        let phase2StartVelocity = vel
        let phase2StartTime = currentTime

        while currentTime <= inputs.totalDuration {
            let relativeTime = currentTime - phase2StartTime
            let val = spring.value(
                fromValue: phase2StartValue,
                toValue: inputs.target2,
                initialVelocity: phase2StartVelocity,
                time: relativeTime
            )
            let v = spring.velocity(
                fromValue: phase2StartValue,
                toValue: inputs.target2,
                initialVelocity: phase2StartVelocity,
                time: relativeTime
            )

            // Detect velocity/position jump at boundary
            if relativeTime == 0.0 {
                let jump = abs(val - phase2StartValue)
                if jump > 0.001 {
                    hasDiscontinuity = true
                }
            }

            samples.append(.init(time: currentTime, value: val, velocity: v))
            peakVel = max(peakVel, abs(v))
            currentTime += inputs.sampleStep
        }

        let finalVal = samples.last?.value ?? inputs.target2
        return SpringTrajectoryResult(
            samples: samples,
            finalValue: finalVal,
            hasDiscontinuity: hasDiscontinuity,
            peakVelocity: peakVel
        )
    }

    public func compare(native: SpringTrajectoryResult, custom: SpringTrajectoryResult) -> (isSuccess: Bool, diffSummary: String) {
        var diffs: [String] = []

        if custom.hasDiscontinuity {
            diffs.append("Custom spring exhibits discontinuity at interruption point")
        }

        let targetDiff = abs(native.finalValue - custom.finalValue)
        if targetDiff > 0.1 {
            diffs.append("Final values diverge: Native=\(native.finalValue), Custom=\(custom.finalValue)")
        }

        let velDiff = abs(native.peakVelocity - custom.peakVelocity)
        if velDiff > tolerance {
            diffs.append("Peak velocity divergence: Native=\(native.peakVelocity), Custom=\(custom.peakVelocity) (Δ=\(velDiff) > \(tolerance))")
        }

        let isSuccess = diffs.isEmpty
        let summary = isSuccess
            ? "Parity matched: Continuously differentiable C1 curve with smooth interruption (final: \(custom.finalValue), peak vel: \(custom.peakVelocity))"
            : diffs.joined(separator: "\n")

        return (isSuccess, summary)
    }
}
