import Foundation

/// Internal representation of animation curves.
public enum AnimationCurve: Hashable, Sendable {
    case linear
    case easeIn
    case easeOut
    case easeInOut
    case timingCurve(Double, Double, Double, Double)
    case spring(Spring)
}

/// A value that defines how view attributes animate over time (`SwiftUI.Animation` in Apple's SwiftUICore).
@frozen public struct Animation: Equatable, Sendable, Hashable {
    public var curve: AnimationCurve
    public var duration: TimeInterval

    public init(curve: AnimationCurve, duration: TimeInterval) {
        self.curve = curve
        self.duration = max(0, duration)
    }

    /// The default animation.
    public static let `default`: Animation = .easeInOut

    /// Linear animation of given duration.
    public static func linear(duration: TimeInterval = 0.35) -> Animation {
        Animation(curve: .linear, duration: duration)
    }

    /// Standard linear animation.
    public static var linear: Animation {
        .linear(duration: 0.35)
    }

    /// Ease in-out animation.
    public static func easeInOut(duration: TimeInterval = 0.35) -> Animation {
        Animation(curve: .easeInOut, duration: duration)
    }

    /// Standard ease in-out animation.
    public static var easeInOut: Animation {
        .easeInOut(duration: 0.35)
    }

    /// Ease in animation.
    public static func easeIn(duration: TimeInterval = 0.35) -> Animation {
        Animation(curve: .easeIn, duration: duration)
    }

    /// Standard ease in animation.
    public static var easeIn: Animation {
        .easeIn(duration: 0.35)
    }

    /// Ease out animation.
    public static func easeOut(duration: TimeInterval = 0.35) -> Animation {
        Animation(curve: .easeOut, duration: duration)
    }

    /// Standard ease out animation.
    public static var easeOut: Animation {
        .easeOut(duration: 0.35)
    }

    /// Custom cubic bezier timing curve.
    public static func timingCurve(_ p1x: Double, _ p1y: Double, _ p2x: Double, _ p2y: Double, duration: TimeInterval = 0.35) -> Animation {
        Animation(curve: .timingCurve(p1x, p1y, p2x, p2y), duration: duration)
    }

    /// Spring animation based on a `Spring` specification.
    public static func spring(_ spring: Spring) -> Animation {
        Animation(curve: .spring(spring), duration: spring.settlingDuration())
    }

    /// Evaluates the value from `from` to `to` at given elapsed `time` with initial velocity `initialVelocity`.
    public func evaluate(from: Double, to: Double, initialVelocity: Double, time: TimeInterval) -> (value: Double, isFinished: Bool) {
        if duration <= 0 {
            return (to, true)
        }

        switch curve {
        case .spring(let spring):
            let v = spring.value(fromValue: from, toValue: to, initialVelocity: initialVelocity, time: time)
            let vel = spring.velocity(fromValue: from, toValue: to, initialVelocity: initialVelocity, time: time)
            let finished = time >= duration || (abs(v - to) < 1e-3 && abs(vel) < 1e-3)
            return (finished ? to : v, finished)

        case .linear:
            let fraction = min(1.0, max(0.0, time / duration))
            let v = from + (to - from) * fraction
            return (v, fraction >= 1.0)

        case .easeIn:
            return eased(from: from, to: to, time: time, 0.42, 0, 1, 1)

        case .easeOut:
            return eased(from: from, to: to, time: time, 0, 0, 0.58, 1)

        case .easeInOut:
            return eased(from: from, to: to, time: time, 0.42, 0, 0.58, 1)

        case let .timingCurve(x1, y1, x2, y2):
            return eased(from: from, to: to, time: time, x1, y1, x2, y2)
        }
    }

    /// Follows the cubic bezier from (0, 0) to (1, 1) with these control points, whose x is time.
    private func eased(
        from: Double, to: Double, time: TimeInterval, _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double
    ) -> (value: Double, isFinished: Bool) {
        let fraction = min(1.0, max(0.0, time / duration))
        guard fraction < 1 else { return (to, true) }
        func bezier(_ first: Double, _ second: Double, _ t: Double) -> Double {
            let s = 1 - t
            return 3 * s * s * t * first + 3 * s * t * t * second + t * t * t
        }
        // Find the parameter whose x is the fraction. x grows with it, so halving converges.
        var low = 0.0
        var high = 1.0
        for _ in 0..<40 {
            let middle = (low + high) / 2
            if bezier(x1, x2, middle) < fraction { low = middle } else { high = middle }
        }
        return (from + (to - from) * bezier(y1, y2, (low + high) / 2), false)
    }
}

extension Animation {
    /// Default spring animation.
    public static var spring: Animation {
        .spring(Spring())
    }

    /// Spring animation with optional parameters.
    public static func spring(response: Double = 0.55, dampingFraction: Double = 0.825, blendDuration: Double = 0) -> Animation {
        .spring(Spring(response: response, dampingRatio: dampingFraction))
    }
}
