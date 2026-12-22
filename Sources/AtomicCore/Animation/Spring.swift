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
            dampingRatio = 1.0 / (1.0 + max(bounce, -0.99))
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

    /// How long the spring takes to stay within `epsilon` of its end.
    public func settlingDuration(fromValue: Double = 0, toValue: Double = 1, initialVelocity: Double = 0, epsilon: Double = 0.001) -> TimeInterval {
        let distance = abs(toValue - fromValue)
        guard epsilon > 0, distance > 0 || initialVelocity != 0 else { return 0 }
        let omega = sqrt(stiffness / mass), zeta = dampingRatio
        if zeta < 1 {
            let decay = zeta * omega
            guard decay > 0 else { return .infinity }
            // What the wave is contained in, position and velocity at the start.
            return max(0, log((distance + abs(initialVelocity) + decay * distance) / epsilon) / decay)
        }
        // Without waves it only comes near: it is found by tenths of a second.
        for tenth in 1...600 {
            let time = Double(tenth) * 0.1
            if abs(value(fromValue: fromValue, toValue: toValue, initialVelocity: initialVelocity, time: time) - toValue) < epsilon {
                return time
            }
        }
        return 60
    }

    /// Creates a spring that settles in `settlingDuration`.
    public init(settlingDuration: TimeInterval, dampingRatio: Double, epsilon: Double = 0.001) {
        let zeta = min(1, max(1e-4, dampingRatio))
        let omega: Double
        if zeta < 1 {
            omega = max(1e-3, -log(epsilon * sqrt(1 - zeta * zeta) / zeta)) / (zeta * max(1e-4, settlingDuration))
        } else {
            // (1 + x) e^-x = epsilon, found by halving.
            var (low, high) = (0.0, 100.0)
            for _ in 0..<60 {
                let middle = (low + high) / 2
                if (1 + middle) * exp(-middle) > epsilon { low = middle } else { high = middle }
            }
            omega = low / max(1e-4, settlingDuration)
        }
        self.init(response: 2 * .pi / omega, dampingRatio: dampingRatio)
    }

    /// How long the movement seems to take.
    public var duration: TimeInterval { response }

    /// How much it bounces: 0 for none, and below 0 when it is held back more than needed.
    public var bounce: Double { dampingRatio > 1 ? 1 / dampingRatio - 1 : 1 - dampingRatio }

    /// How long the spring takes to settle.
    public var settlingDuration: TimeInterval { settlingDuration(fromValue: 0, toValue: 1) }

    // MARK: Any value

    /// How far the spring has gone at `time`, from 0 to 1, and what a velocity at the start adds.
    private func parts(at time: TimeInterval) -> (reached: Double, launched: Double) {
        (value(fromValue: 0, toValue: 1, initialVelocity: 0, time: time),
         value(fromValue: 0, toValue: 0, initialVelocity: 1, time: time))
    }

    /// The value at `time` of a spring that goes from zero to `target`.
    public func value<V: VectorArithmetic>(target: V, initialVelocity: V = .zero, time: TimeInterval) -> V {
        let (reached, launched) = parts(at: time)
        return target.scaled(by: reached) + initialVelocity.scaled(by: launched)
    }

    /// The velocity at `time` of a spring that goes from zero to `target`.
    public func velocity<V: VectorArithmetic>(target: V, initialVelocity: V = .zero, time: TimeInterval) -> V {
        target.scaled(by: velocity(fromValue: 0, toValue: 1, initialVelocity: 0, time: time))
            + initialVelocity.scaled(by: velocity(fromValue: 0, toValue: 0, initialVelocity: 1, time: time))
    }

    /// Moves `value` and `velocity` on by `deltaTime` toward `target`.
    public func update<V: VectorArithmetic>(value: inout V, velocity: inout V, target: V, deltaTime: TimeInterval) {
        let distance = target - value, start = velocity
        value += self.value(target: distance, initialVelocity: start, time: deltaTime)
        velocity = self.velocity(target: distance, initialVelocity: start, time: deltaTime)
    }

    /// The force on something at `position` that moves at `velocity`.
    public func force<V: VectorArithmetic>(target: V, position: V, velocity: V) -> V {
        (target - position).scaled(by: stiffness) - velocity.scaled(by: damping)
    }

    /// How long the spring takes to stay within `epsilon` of `target`.
    public func settlingDuration<V: VectorArithmetic>(target: V, initialVelocity: V = .zero, epsilon: Double) -> TimeInterval {
        settlingDuration(fromValue: 0, toValue: target.magnitudeSquared.squareRoot(),
                         initialVelocity: initialVelocity.magnitudeSquared.squareRoot(), epsilon: epsilon)
    }

    /// The value at `time` between two animatable ones.
    public func value<V: Animatable>(fromValue: V, toValue: V, initialVelocity: V, time: TimeInterval) -> V {
        var result = toValue
        let from = fromValue.animatableData
        result.animatableData = from + value(target: toValue.animatableData - from,
                                             initialVelocity: initialVelocity.animatableData, time: time)
        return result
    }

    /// The velocity at `time` between two animatable values.
    public func velocity<V: Animatable>(fromValue: V, toValue: V, initialVelocity: V, time: TimeInterval) -> V {
        var result = toValue
        result.animatableData = velocity(target: toValue.animatableData - fromValue.animatableData,
                                         initialVelocity: initialVelocity.animatableData, time: time)
        return result
    }

    /// The force on something on its way between two animatable values.
    public func force<V: Animatable>(fromValue: V, toValue: V, position: V, velocity: V) -> V {
        var result = toValue
        result.animatableData = force(target: toValue.animatableData - fromValue.animatableData,
                                      position: position.animatableData, velocity: velocity.animatableData)
        return result
    }

    // MARK: Presets

    /// A spring that does not bounce.
    public static var smooth: Spring { smooth() }

    /// A spring that bounces only as much as `extraBounce`.
    public static func smooth(duration: TimeInterval = 0.5, extraBounce: Double = 0) -> Spring {
        Spring(duration: duration, bounce: extraBounce)
    }

    /// A spring that bounces a little.
    public static var snappy: Spring { snappy() }

    /// A spring that bounces a little, and `extraBounce` more.
    public static func snappy(duration: TimeInterval = 0.5, extraBounce: Double = 0) -> Spring {
        Spring(duration: duration, bounce: 0.15 + extraBounce)
    }

    /// A spring that bounces.
    public static var bouncy: Spring { bouncy() }

    /// A spring that bounces, and `extraBounce` more.
    public static func bouncy(duration: TimeInterval = 0.5, extraBounce: Double = 0) -> Spring {
        Spring(duration: duration, bounce: 0.3 + extraBounce)
    }
}
