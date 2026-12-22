import AtomicGraph

/// The value of an animatable attribute [O, FASE9 §1 `AnimatableAttribute.updateValue`].
///
/// - Without an animation in the transaction, the value jumps to its source in the same cycle (D4).
/// - With an animation, it interpolates from its previous value to the target, preserving velocity across interruptions.
/// - The transaction is read without creating a dependency edge, as Apple does [O, FASE9 §1 #4]: changing only the
///   transaction does not run the rule again (D1).
@_spi(Host) public struct AnimatableValueRule: StatefulRule {
    public typealias Value = Double

    /// The attribute the value follows.
    public let source: Attribute<Double>
    /// The transaction in effect, read without an edge.
    public let transaction: Attribute<Transaction>?
    /// Host time in seconds, supplied by the host (D3).
    public let time: Attribute<Double>?
    /// Test hook: called once per run.
    public let onUpdate: (() -> Void)?

    private var current: Double?
    private var lastTarget: Double?
    private var lastEvaluatedTime: Double?
    private var lastValue: Double?
    private var currentVelocity: Double = 0

    private var animating = false
    private var from: Double = 0
    private var to: Double = 0
    private var startTime: Double = 0
    private var activeAnimation: Animation?

    /// Creates a rule that follows `source`.
    public init(source: Attribute<Double>, transaction: Attribute<Transaction>? = nil,
                time: Attribute<Double>? = nil, onUpdate: (() -> Void)? = nil) {
        self.source = source
        self.transaction = transaction
        self.time = time
        self.onUpdate = onUpdate
    }

    /// No value before the first run.
    public static var initialValue: Double? { nil }

    /// Updates the value for the current source, transaction and time.
    public mutating func updateValue() {
        onUpdate?()

        var currentAnimation: Animation?
        if let transaction {
            let token = Graph.clearUpdate()
            let tx = transaction.value
            if !tx.disablesAnimations {
                currentAnimation = tx.animation
            }
            Graph.setUpdate(token)
        }

        let target = source.value
        let needsTime = animating || target != lastTarget
        let now = needsTime ? (time?.value ?? 0) : 0

        // Compute current velocity from last delta
        if let prevTime = lastEvaluatedTime, let prevVal = lastValue, now > prevTime {
            let dt = now - prevTime
            currentVelocity = (hasValue ? value - prevVal : 0) / dt
        }
        lastEvaluatedTime = now

        if current == nil {
            current = target
            lastTarget = target
            lastValue = target
            currentVelocity = 0
        }

        if target != lastTarget {
            lastTarget = target
            if let currentAnimation, currentAnimation.duration > 0, let previous = current {
                from = previous
                to = target
                startTime = now

                // Interrupted animation with existing velocity uses spring / velocity blending
                if animating && abs(currentVelocity) > 1e-4 {
                    // Apple's velocity tracking: initialVelocity is absorbed via spring
                    if case .spring = currentAnimation.curve {
                        activeAnimation = currentAnimation
                    } else if currentAnimation.duration.isFinite {
                        activeAnimation = .spring(Spring(duration: currentAnimation.duration, bounce: 0))
                    } else {
                        activeAnimation = currentAnimation
                    }
                } else {
                    activeAnimation = currentAnimation
                    currentVelocity = 0
                }
                animating = true
            } else {
                current = target
                animating = false
                currentVelocity = 0
            }
        }

        if animating, let anim = activeAnimation {
            let elapsed = max(0, now - startTime)
            let result = anim.evaluate(from: from, to: to, initialVelocity: currentVelocity, time: elapsed)
            current = result.value
            if result.isFinished {
                animating = false
                currentVelocity = 0
            }
        }

        let output = current ?? target
        lastValue = output
        value = output
    }
}
