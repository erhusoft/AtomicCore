import Foundation

/// A spring model representation matching `SwiftUI.Spring` in Apple's SwiftUICore.
public struct Spring: Hashable, Sendable {
    /// Mass of the object attached to the spring.
    public var mass: Double
    /// Stiffness (spring constant k).
    public var stiffness: Double
    /// Damping coefficient (c).
    public var damping: Double
    /// Whether over-damping is permitted.
    public var allowOverDamping: Bool

    /// Creates a spring with explicit physical properties: mass, stiffness, and damping.
    public init(mass: Double = 1.0, stiffness: Double, damping: Double, allowOverDamping: Bool = false) {
        self.mass = max(1e-5, mass)
        self.stiffness = max(1e-5, stiffness)
        self.damping = max(0, damping)
        self.allowOverDamping = allowOverDamping
    }

    /// Creates a spring from response duration and damping ratio.
    ///
    /// - Parameters:
    ///   - response: The stiffness of the spring, defined as an approximate duration in seconds.
    ///   - dampingRatio: The amount of drag applied to the spring (1.0 is critically damped).
    public init(response: Double, dampingRatio: Double) {
        let r = max(1e-4, response)
        let zeta = max(0, dampingRatio)
        let omega = (2.0 * .pi) / r
        let k = omega * omega
        let c = 2.0 * zeta * omega
        self.init(mass: 1.0, stiffness: k, damping: c, allowOverDamping: true)
    }

    /// Creates a spring from duration and bounce.
    ///
    /// - Parameters:
    ///   - duration: The perceptual duration of the spring motion.
    ///   - bounce: How bouncy the spring is, where 0.0 is smooth (critically damped) and > 0 adds oscillation.
    public init(duration: TimeInterval = 0.5, bounce: Double = 0.0) {
        let d = max(1e-4, duration)
        let dampingRatio: Double
        if bounce <= 0 {
            dampingRatio = 1.0 - bounce
        } else {
            dampingRatio = max(0.05, 1.0 - bounce)
        }
        self.init(response: d, dampingRatio: dampingRatio)
    }

    /// Response duration of the spring.
    public var response: Double {
        let omega = sqrt(stiffness / mass)
        guard omega > 0 else { return 0 }
        return (2.0 * .pi) / omega
    }

    /// Damping ratio (zeta) of the spring.
    public var dampingRatio: Double {
        2.0 * sqrt(stiffness * mass) > 0 ? damping / (2.0 * sqrt(stiffness * mass)) : 1.0
    }

    /// Evaluates the 1D position $x(t)$ of the spring where $x(0) = \text{fromValue}$, $x(\infty) = \text{toValue}$,
    /// and $x'(0) = \text{initialVelocity}$.
    public func value(fromValue: Double, toValue: Double, initialVelocity: Double, time: TimeInterval) -> Double {
        if time <= 0 { return fromValue }
        let delta = fromValue - toValue
        if abs(delta) < 1e-9 && abs(initialVelocity) < 1e-9 {
            return toValue
        }

        let m = mass
        let k = stiffness
        let c = damping
        let omega0 = sqrt(k / m)
        let zeta = c / (2.0 * sqrt(k * m))

        if zeta < 1.0 {
            // Under-damped (oscillatory)
            let omegaD = omega0 * sqrt(1.0 - zeta * zeta)
            let decay = exp(-zeta * omega0 * time)
            let a = delta
            let b = (initialVelocity + zeta * omega0 * delta) / omegaD
            let offset = decay * (a * cos(omegaD * time) + b * sin(omegaD * time))
            return toValue + offset
        } else if abs(zeta - 1.0) < 1e-5 || !allowOverDamping {
            // Critically damped
            let decay = exp(-omega0 * time)
            let a = delta
            let b = initialVelocity + omega0 * delta
            let offset = decay * (a + b * time)
            return toValue + offset
        } else {
            // Over-damped
            let r = omega0 * sqrt(zeta * zeta - 1.0)
            let lambda1 = -zeta * omega0 + r
            let lambda2 = -zeta * omega0 - r
            let c2 = (initialVelocity - lambda1 * delta) / (lambda2 - lambda1)
            let c1 = delta - c2
            let offset = c1 * exp(lambda1 * time) + c2 * exp(lambda2 * time)
            return toValue + offset
        }
    }

    /// Evaluates the 1D velocity $v(t) = x'(t)$ of the spring.
    public func velocity(fromValue: Double, toValue: Double, initialVelocity: Double, time: TimeInterval) -> Double {
        if time <= 0 { return initialVelocity }
        let delta = fromValue - toValue
        let m = mass
        let k = stiffness
        let c = damping
        let omega0 = sqrt(k / m)
        let zeta = c / (2.0 * sqrt(k * m))

        if zeta < 1.0 {
            let omegaD = omega0 * sqrt(1.0 - zeta * zeta)
            let decay = exp(-zeta * omega0 * time)
            let a = delta
            let b = (initialVelocity + zeta * omega0 * delta) / omegaD
            let posOffset = a * cos(omegaD * time) + b * sin(omegaD * time)
            let posDerivative = -a * omegaD * sin(omegaD * time) + b * omegaD * cos(omegaD * time)
            return -zeta * omega0 * decay * posOffset + decay * posDerivative
        } else if abs(zeta - 1.0) < 1e-5 || !allowOverDamping {
            let decay = exp(-omega0 * time)
            let a = delta
            let b = initialVelocity + omega0 * delta
            return -omega0 * decay * (a + b * time) + decay * b
        } else {
            let r = omega0 * sqrt(zeta * zeta - 1.0)
            let lambda1 = -zeta * omega0 + r
            let lambda2 = -zeta * omega0 - r
            let c2 = (initialVelocity - lambda1 * delta) / (lambda2 - lambda1)
            let c1 = delta - c2
            return c1 * lambda1 * exp(lambda1 * time) + c2 * lambda2 * exp(lambda2 * time)
        }
    }

    /// Calculates the settling duration until the spring amplitude stays within `epsilon`.
    public func settlingDuration(fromValue: Double = 0, toValue: Double = 1, initialVelocity: Double = 0, epsilon: Double = 0.001) -> TimeInterval {
        let delta = abs(fromValue - toValue)
        let v0 = abs(initialVelocity)
        if delta < epsilon && v0 < epsilon { return 0 }
        let omega0 = sqrt(stiffness / mass)
        let zeta = damping / (2.0 * sqrt(stiffness * mass))
        let effectiveOmega = zeta < 1.0 ? zeta * omega0 : (zeta - sqrt(max(0, zeta * zeta - 1.0))) * omega0
        let factor = max(1.0, (delta + v0) / epsilon)
        let estimated = log(factor) / max(1e-4, effectiveOmega)
        return max(0.1, min(10.0, estimated))
    }

    /// Preset smooth spring (no bounce).
    public static var smooth: Spring {
        Spring(duration: 0.5, bounce: 0.0)
    }

    /// Preset snappy spring (small bounce).
    public static var snappy: Spring {
        Spring(duration: 0.5, bounce: 0.15)
    }

    /// Preset bouncy spring.
    public static var bouncy: Spring {
        Spring(duration: 0.5, bounce: 0.3)
    }
}
