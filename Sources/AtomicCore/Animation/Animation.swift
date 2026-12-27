import Foundation

/// Internal representation of animation curves.
public enum AnimationCurve: Hashable, Sendable {
    case linear
    case easeIn
    case easeOut
    case easeInOut
    case timingCurve(Double, Double, Double, Double)
    case spring(Spring)
    /// Follows a unit curve over the duration.
    case unitCurve(UnitCurve)
    /// Asks a custom animation for each value.
    case custom(AnyCustomAnimation)
    /// A spring that leaves with a velocity, in times the distance to go per second.
    case launchedSpring(Spring, velocity: Double)
    /// Another animation, after a wait.
    indirect case delay(Animation, TimeInterval)
    /// Another animation, that many times as fast.
    indirect case speed(Animation, Double)
    /// Another animation over and over, without end when there is no count.
    indirect case repeated(Animation, count: Int?, autoreverses: Bool)
    /// Another animation that counts as done after some time.
    indirect case logicallyComplete(Animation, after: TimeInterval)
}

/// A `CustomAnimation` kept in an `Animation`.
public struct AnyCustomAnimation: Hashable, Sendable {
    let base: any CustomAnimation

    init(_ base: any CustomAnimation) {
        self.base = base
    }

    public static func == (lhs: AnyCustomAnimation, rhs: AnyCustomAnimation) -> Bool {
        equal(lhs.base, rhs.base)
    }

    private static func equal<A: CustomAnimation>(_ lhs: A, _ rhs: any CustomAnimation) -> Bool {
        (rhs as? A) == lhs
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(ObjectIdentifier(type(of: base)))
        hasher.combine(AnyHashable(base))
    }

    /// The part of `value` reached at `time`, or `nil` once the animation is over.
    func animate(_ value: Double, time: TimeInterval) -> Double? {
        var context = AnimationContext<Double>(state: AnimationState(value: value))
        return base.animate(value: value, time: time, context: &context)
    }

    /// How long it runs, found by asking it frame by frame, up to a minute.
    func estimatedDuration() -> TimeInterval {
        var time = 0.0
        while time < 60, animate(1, time: time) != nil { time += 1.0 / 60 }
        return time
    }
}

/// A value that defines how view attributes animate over time (`SwiftUI.Animation` in Apple's SwiftUICore).
@frozen public struct Animation: Equatable, Sendable, Hashable {
    public var curve: AnimationCurve
    public var duration: TimeInterval
    /// Whether it is the default one, which is not equal to any other.
    var isDefault = false
    /// The time given to blend a spring with the one before.
    var blendDuration: TimeInterval = 0

    public init(curve: AnimationCurve, duration: TimeInterval) {
        self.curve = curve
        self.duration = max(0, duration)
    }

    /// The default animation, which moves as `smooth` does.
    public static let `default`: Animation = {
        var animation = Animation.smooth
        animation.isDefault = true
        return animation
    }()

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

    /// Follows `curve` over `duration` (`SwiftUI.Animation.timingCurve(_:duration:)`).
    public static func timingCurve(_ curve: UnitCurve, duration: TimeInterval) -> Animation {
        Animation(curve: .unitCurve(curve), duration: duration)
    }

    /// An animation that asks `base` for its values (`SwiftUI.Animation.init(_:)`).
    public init<A: CustomAnimation>(_ base: A) {
        let custom = AnyCustomAnimation(base)
        self.init(curve: .custom(custom), duration: custom.estimatedDuration())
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

        case .unitCurve(let unit):
            let fraction = min(1.0, max(0.0, time / duration))
            return (from + (to - from) * unit.value(at: fraction), fraction >= 1.0)

        case let .launchedSpring(spring, velocity):
            return Animation(curve: .spring(spring), duration: duration).evaluate(
                from: from, to: to, initialVelocity: initialVelocity + velocity * (to - from), time: time)

        case let .delay(inner, delay):
            guard time >= delay else { return (from, false) }
            return inner.evaluate(from: from, to: to, initialVelocity: initialVelocity, time: time - delay)

        case let .speed(inner, speed):
            guard speed > 0 else { return (from, false) }
            return inner.evaluate(from: from, to: to, initialVelocity: initialVelocity / speed, time: time * speed)

        case let .repeated(inner, count, autoreverses):
            guard inner.duration > 0, inner.duration.isFinite else {
                return inner.evaluate(from: from, to: to, initialVelocity: initialVelocity, time: time)
            }
            let round = (max(0, time) / inner.duration).rounded(.down)
            if let count, round >= Double(count) { return (to, true) }
            let elapsed = max(0, time) - round * inner.duration
            // Every other time it goes back.
            let isBackwards = autoreverses && round.truncatingRemainder(dividingBy: 2) == 1
            let reached = inner.evaluate(from: from, to: to, initialVelocity: round == 0 ? initialVelocity : 0,
                                         time: isBackwards ? inner.duration - elapsed : elapsed)
            return (reached.value, false)

        case let .logicallyComplete(inner, _):
            return inner.evaluate(from: from, to: to, initialVelocity: initialVelocity, time: time)

        case .custom(let custom):
            guard let reached = custom.animate(to - from, time: time) else { return (to, true) }
            return (from + reached, false)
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
    /// A spring that does not bounce.
    public static var spring: Animation { .spring(Spring()) }

    /// A spring made from its response and how much it is held back.
    @_disfavoredOverload
    public static func spring(response: Double = 0.5, dampingFraction: Double = 1, blendDuration: TimeInterval = 0) -> Animation {
        .spring(Spring(response: response, dampingRatio: dampingFraction), blendDuration: blendDuration)
    }

    /// A spring made from how long it seems to take and how much it bounces.
    public static func spring(duration: TimeInterval = 0.5, bounce: Double = 0, blendDuration: Double = 0) -> Animation {
        .spring(Spring(duration: duration, bounce: bounce), blendDuration: blendDuration)
    }

    /// Follows `spring`.
    public static func spring(_ spring: Spring, blendDuration: TimeInterval) -> Animation {
        var animation = Animation.spring(spring)
        animation.blendDuration = blendDuration
        return animation
    }

    /// A quick spring for what follows the hand.
    public static var interactiveSpring: Animation { .interactiveSpring() }

    /// A quick spring for what follows the hand.
    @_disfavoredOverload
    public static func interactiveSpring(
        response: Double = 0.15, dampingFraction: Double = 0.86, blendDuration: TimeInterval = 0.25
    ) -> Animation {
        .spring(Spring(response: response, dampingRatio: dampingFraction), blendDuration: blendDuration)
    }

    /// A quick spring for what follows the hand.
    public static func interactiveSpring(
        duration: TimeInterval = 0.15, extraBounce: Double = 0, blendDuration: TimeInterval = 0.25
    ) -> Animation {
        .spring(Spring(duration: duration, bounce: 0.15 + extraBounce), blendDuration: blendDuration)
    }

    /// A spring that does not bounce.
    public static var smooth: Animation { .spring(.smooth) }

    /// A spring that bounces only as much as `extraBounce`.
    public static func smooth(duration: TimeInterval = 0.5, extraBounce: Double = 0) -> Animation {
        .spring(.smooth(duration: duration, extraBounce: extraBounce))
    }

    /// A spring that bounces a little.
    public static var snappy: Animation { .spring(.snappy) }

    /// A spring that bounces a little, and `extraBounce` more.
    public static func snappy(duration: TimeInterval = 0.5, extraBounce: Double = 0) -> Animation {
        .spring(.snappy(duration: duration, extraBounce: extraBounce))
    }

    /// A spring that bounces.
    public static var bouncy: Animation { .spring(.bouncy) }

    /// A spring that bounces, and `extraBounce` more.
    public static func bouncy(duration: TimeInterval = 0.5, extraBounce: Double = 0) -> Animation {
        .spring(.bouncy(duration: duration, extraBounce: extraBounce))
    }

    /// A spring whose value adds to the ones under way.
    public static var interpolatingSpring: Animation { .interpolatingSpring(Spring()) }

    /// A spring that leaves with `initialVelocity`, in times the distance to go per second. Unlike the others, it does not
    /// take over from the one before: what both do is added.
    public static func interpolatingSpring(_ spring: Spring, initialVelocity: Double = 0) -> Animation {
        Animation(curve: .launchedSpring(spring, velocity: initialVelocity),
                  duration: spring.settlingDuration(fromValue: 0, toValue: 1, initialVelocity: initialVelocity))
    }

    /// A spring made from its physical properties.
    public static func interpolatingSpring(
        mass: Double = 1, stiffness: Double, damping: Double, initialVelocity: Double = 0
    ) -> Animation {
        .interpolatingSpring(Spring(mass: mass, stiffness: stiffness, damping: damping, allowOverDamping: true),
                             initialVelocity: initialVelocity)
    }

    /// A spring made from how long it seems to take and how much it bounces.
    public static func interpolatingSpring(
        duration: TimeInterval = 0.5, bounce: Double = 0, initialVelocity: Double = 0
    ) -> Animation {
        .interpolatingSpring(Spring(duration: duration, bounce: bounce), initialVelocity: initialVelocity)
    }

    // MARK: Changing an animation

    /// This animation after `delay` seconds.
    public func delay(_ delay: TimeInterval) -> Animation {
        Animation(curve: .delay(self, delay), duration: duration + delay)
    }

    /// This animation, `speed` times as fast.
    public func speed(_ speed: Double) -> Animation {
        Animation(curve: .speed(self, speed), duration: speed > 0 ? duration / speed : .infinity)
    }

    /// This animation `repeatCount` times, every other one backwards unless told otherwise.
    public func repeatCount(_ repeatCount: Int, autoreverses: Bool = true) -> Animation {
        Animation(curve: .repeated(self, count: max(0, repeatCount), autoreverses: autoreverses),
                  duration: duration * Double(max(0, repeatCount)))
    }

    /// This animation over and over, every other time backwards unless told otherwise.
    public func repeatForever(autoreverses: Bool = true) -> Animation {
        Animation(curve: .repeated(self, count: nil, autoreverses: autoreverses), duration: duration > 0 ? .infinity : 0)
    }

    /// This animation, that counts as done after `duration` seconds.
    public func logicallyComplete(after duration: TimeInterval) -> Animation {
        Animation(curve: .logicallyComplete(self, after: duration), duration: self.duration)
    }

    /// When the animation counts as done, if before it stops.
    var logicalDuration: TimeInterval {
        switch curve {
        case let .logicallyComplete(_, after): after
        case let .spring(spring), let .launchedSpring(spring, _): min(spring.response, duration)
        case let .delay(inner, delay): inner.logicalDuration + delay
        case let .speed(inner, speed): speed > 0 ? inner.logicalDuration / speed : .infinity
        default: duration
        }
    }
}

// MARK: - Asking an animation for its values

extension Animation: CustomAnimation {
    /// The custom animation this one is made from: itself, when it is one of the system.
    public var base: any CustomAnimation {
        if case .custom(let custom) = curve { return custom.base }
        return self
    }

    /// The part of `value` reached at `time`, or `nil` once the animation is over.
    public func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        if case .custom(let custom) = curve { return custom.base.animate(value: value, time: time, context: &context) }
        let reached = evaluate(from: 0, to: 1, initialVelocity: 0, time: time)
        if case let .logicallyComplete(_, after) = curve, time >= after { context.isLogicallyComplete = true }
        return reached.isFinished ? nil : value.scaled(by: reached.value)
    }

    public func velocity<V: VectorArithmetic>(value: V, time: TimeInterval, context: AnimationContext<V>) -> V? {
        if case .custom(let custom) = curve { return custom.base.velocity(value: value, time: time, context: context) }
        guard !evaluate(from: 0, to: 1, initialVelocity: 0, time: time).isFinished else { return nil }
        if case .spring(let spring) = curve {
            return value.scaled(by: spring.velocity(fromValue: 0, toValue: 1, initialVelocity: 0, time: time))
        }
        let step = 1e-4, start = max(0, time - step)
        let before = evaluate(from: 0, to: 1, initialVelocity: 0, time: start).value
        let after = evaluate(from: 0, to: 1, initialVelocity: 0, time: start + 2 * step).value
        return value.scaled(by: (after - before) / (2 * step))
    }

    public func shouldMerge<V: VectorArithmetic>(
        previous: Animation, value: V, time: TimeInterval, context: inout AnimationContext<V>
    ) -> Bool {
        if case .custom(let custom) = curve {
            return custom.base.shouldMerge(previous: previous, value: value, time: time, context: &context)
        }
        if case .spring = curve, case .spring = previous.curve { return true }
        return false
    }
}

extension Animation: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    /// The short SwiftUI type name and `SwiftUI.`-qualified type name for modified animation descriptions
    /// (`[O: AtomicUI/Probes, \`values\`]`).
    private var descriptionTypeNames: (short: String, qualified: String) {
        if isDefault { return ("DefaultAnimation", "SwiftUI.DefaultAnimation") }
        return switch curve {
        case .linear, .easeIn, .easeOut, .easeInOut, .timingCurve:
            ("BezierAnimation", "SwiftUI.BezierAnimation")
        case .unitCurve:
            ("UnitCurveAnimation", "SwiftUI.UnitCurveAnimation")
        case .spring:
            ("FluidSpringAnimation", "SwiftUI.FluidSpringAnimation")
        case .launchedSpring:
            ("SpringAnimation", "SwiftUI.SpringAnimation")
        case .delay(let inner, _):
            modifiedTypeNames(base: inner, modifier: "DelayAnimation")
        case .speed(let inner, _):
            modifiedTypeNames(base: inner, modifier: "SpeedAnimation")
        case .repeated(let inner, _, _):
            modifiedTypeNames(base: inner, modifier: "RepeatAnimation")
        case .logicallyComplete(let inner, _):
            modifiedTypeNames(base: inner, modifier: "LogicalCompletionModifier")
        case .custom(let custom):
            (String(describing: type(of: custom.base)), String(reflecting: type(of: custom.base)))
        }
    }

    private func modifiedTypeNames(base: Animation, modifier: String) -> (short: String, qualified: String) {
        let inner = base.descriptionTypeNames
        return (
            "InternalCustomAnimationModifiedContent<\(inner.short), \(modifier)>",
            "SwiftUI.InternalCustomAnimationModifiedContent<\(inner.qualified), SwiftUI.\(modifier)>"
        )
    }

    private func modifiedDescription(
        base: Animation, modifierType: String, modifierValue: String, qualified: Bool
    ) -> String {
        let inner = base.descriptionTypeNames
        let wrapperName = qualified
            ? "SwiftUI.InternalCustomAnimationModifiedContent<\(inner.qualified), SwiftUI.\(modifierType)>"
            : "InternalCustomAnimationModifiedContent<\(inner.short), \(modifierType)>"
        return "\(wrapperName)(_base: SwiftUI.CustomAnimationModifiedContent<\(inner.qualified), SwiftUI.\(modifierType)>"
            + "(base: \(base.qualifiedDescription), modifier: \(modifierValue)))"
    }

    private var qualifiedDescription: String {
        switch curve {
        case let .delay(inner, delay):
            modifiedDescription(base: inner, modifierType: "DelayAnimation", modifierValue: "SwiftUI.DelayAnimation(delay: \(delay))", qualified: true)
        case let .speed(inner, speed):
            modifiedDescription(base: inner, modifierType: "SpeedAnimation", modifierValue: "SwiftUI.SpeedAnimation(speed: \(speed))", qualified: true)
        case let .repeated(inner, count, autoreverses):
            modifiedDescription(
                base: inner,
                modifierType: "RepeatAnimation",
                modifierValue: "SwiftUI.RepeatAnimation(repeatCount: \(count.map { "Optional(\($0))" } ?? "nil"), autoreverses: \(autoreverses))",
                qualified: true
            )
        case let .logicallyComplete(inner, after):
            modifiedDescription(
                base: inner,
                modifierType: "LogicalCompletionModifier",
                modifierValue: "SwiftUI.LogicalCompletionModifier(duration: \(after))",
                qualified: true
            )
        case .custom(let custom):
            String(reflecting: custom.base)
        default:
            "SwiftUI.\(description)"
        }
    }

    /// The same text as SwiftUI gives (`[O: AtomicUI/Probes, \`values\`]`).
    public var description: String {
        func bezier(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> String {
            let solver = UnitCurve.CubicSolver(UnitPoint(x: x1, y: y1), UnitPoint(x: x2, y: y2))
            return "BezierAnimation(duration: \(duration), curve: \(solver.description))"
        }
        if isDefault { return "DefaultAnimation()" }
        return switch curve {
        case .linear: bezier(0, 0, 1, 1)
        case .easeIn: bezier(0.42, 0, 1, 1)
        case .easeOut: bezier(0, 0, 0.58, 1)
        case .easeInOut: bezier(0.42, 0, 0.58, 1)
        case let .timingCurve(x1, y1, x2, y2): bezier(x1, y1, x2, y2)
        case .unitCurve(let curve): "UnitCurveAnimation(duration: \(duration), curve: \(curve.functionDescription))"
        case .spring(let spring):
            "FluidSpringAnimation(response: \(spring.response), dampingFraction: \(spring.dampingRatio), blendDuration: \(blendDuration))"
        case let .launchedSpring(spring, velocity):
            "SpringAnimation(mass: \(spring.mass), stiffness: \(spring.stiffness), damping: \(spring.damping), "
                + "initialVelocity: SwiftUI._Velocity<Swift.Double>(valuePerSecond: \(velocity)))"
        case let .delay(inner, delay):
            modifiedDescription(base: inner, modifierType: "DelayAnimation", modifierValue: "SwiftUI.DelayAnimation(delay: \(delay))", qualified: false)
        case let .speed(inner, speed):
            modifiedDescription(base: inner, modifierType: "SpeedAnimation", modifierValue: "SwiftUI.SpeedAnimation(speed: \(speed))", qualified: false)
        case let .repeated(inner, count, autoreverses):
            modifiedDescription(
                base: inner,
                modifierType: "RepeatAnimation",
                modifierValue: "SwiftUI.RepeatAnimation(repeatCount: \(count.map { "Optional(\($0))" } ?? "nil"), autoreverses: \(autoreverses))",
                qualified: false
            )
        case let .logicallyComplete(inner, after):
            modifiedDescription(
                base: inner,
                modifierType: "LogicalCompletionModifier",
                modifierValue: "SwiftUI.LogicalCompletionModifier(duration: \(after))",
                qualified: false
            )
        case .custom(let custom): "\(custom.base)"
        }
    }

    public var debugDescription: String {
        if case .custom(let custom) = curve { return "AnyAnimator(\(String(reflecting: custom.base)))" }
        return "AnyAnimator(SwiftUI.\(description))"
    }

    public var customMirror: Mirror {
        if case .custom(let custom) = curve { return Mirror(self, children: ["base": custom.base]) }
        return Mirror(self, children: ["curve": curve, "duration": duration])
    }
}
