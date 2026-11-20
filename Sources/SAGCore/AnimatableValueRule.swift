import SwiftAttributeGraph

/// The value of an animatable attribute. For now it implements only the path without animation: the value jumps to
/// its source in the same cycle [O, FASE9 §1 `AnimatableAttribute.updateValue`; D4 in DISENO-C9-ANIMACION]. The animated
/// path comes in a later step, with the transaction input.
@_spi(Host) public struct AnimatableValueRule: StatefulRule {
    public typealias Value = Double

    /// The attribute the value follows.
    public let source: Attribute<Double>

    /// Creates a rule that follows `source`.
    public init(source: Attribute<Double>) {
        self.source = source
    }

    /// No value before the first run.
    public static var initialValue: Double? { nil }

    /// Sets the value to the source's current value.
    public mutating func updateValue(_ context: inout RuleContext<Double>) {
        context.value = source.value
    }
}
