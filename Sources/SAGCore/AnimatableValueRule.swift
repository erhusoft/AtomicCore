import SwiftAttributeGraph

/// The value of an animatable attribute [O, FASE9 §1 `AnimatableAttribute.updateValue`].
///
/// - Without an animation in the transaction, the value jumps to its source in the same cycle (D4).
/// - With a fixed-duration animation, it moves linearly from its previous value to the new target, using the host time
///   (D3, D5). The animation state lives in the rule's body (D2).
/// - The transaction is read without creating a dependency edge, as Apple does [O, FASE9 §1 #4]: changing only the
///   transaction does not run the rule again (D1).
///
/// Spring and other curves are not implemented yet [?].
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
    private var animating = false
    private var from: Double = 0
    private var to: Double = 0
    private var startTime: Double = 0
    private var duration: Double = 0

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
    public mutating func updateValue(_ context: inout RuleContext<Double>) {
        onUpdate?()

        var animationDuration: Double?
        if let transaction {
            let token = Graph.clearUpdate()
            animationDuration = transaction.value.animationDuration
            Graph.setUpdate(token)
        }

        let target = source.value
        let needsTime = animating || target != lastTarget
        let now = needsTime ? (time?.value ?? 0) : 0

        if current == nil {
            current = target
            lastTarget = target
        }

        if target != lastTarget {
            lastTarget = target
            if let animationDuration, animationDuration > 0, let previous = current {
                from = previous
                to = target
                startTime = now
                duration = animationDuration
                animating = true
            } else {
                current = target
                animating = false
            }
        }

        if animating {
            let fraction = min(1, max(0, (now - startTime) / duration))
            current = from + (to - from) * fraction
            if fraction >= 1 {
                animating = false
            }
        }

        context.value = current ?? target
    }
}
