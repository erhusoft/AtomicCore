import SwiftAttributeGraph

/// The value of an animatable attribute. For now it implements only the path without animation: the value jumps to
/// its source in the same cycle [O, FASE9 §1 `AnimatableAttribute.updateValue`; D4 in DISENO-C9-ANIMACION]. The animated
/// path comes in a later step.
///
/// The transaction is read without creating a dependency edge, as Apple does [O, FASE9 §1 #4: `ClearUpdate`/`SetUpdate`
/// around the read]: changing only the transaction does not run the rule again.
@_spi(Host) public struct AnimatableValueRule: StatefulRule {
    public typealias Value = Double

    /// The attribute the value follows.
    public let source: Attribute<Double>
    /// The transaction in effect, read without an edge.
    public let transaction: Attribute<Transaction>?
    /// Test hook: called once per run.
    public let onUpdate: (() -> Void)?

    /// Creates a rule that follows `source`, reading `transaction` without an edge when given.
    public init(source: Attribute<Double>, transaction: Attribute<Transaction>? = nil,
                onUpdate: (() -> Void)? = nil) {
        self.source = source
        self.transaction = transaction
        self.onUpdate = onUpdate
    }

    /// No value before the first run.
    public static var initialValue: Double? { nil }

    /// Sets the value to the source's current value.
    public mutating func updateValue(_ context: inout RuleContext<Double>) {
        onUpdate?()
        if let transaction {
            let token = Graph.clearUpdate()
            _ = transaction.value
            Graph.setUpdate(token)
        }
        context.value = source.value
    }
}
