/// `SimultaneousGesture`: both children receive every event and are recognized independently. The gesture is recognized
/// when both are [D4 in DISENO-C11].
@_spi(Host) public struct SimultaneousRecognizer<First: GestureRecognizing, Second: GestureRecognizing>: GestureRecognizing {
    /// The first child.
    @_spi(Host) public var first: First
    /// The second child.
    @_spi(Host) public var second: Second

    /// Creates a simultaneous gesture.
    @_spi(Host) public init(first: First, second: Second) {
        self.first = first
        self.second = second
    }

    /// Recognized when both children are recognized.
    @_spi(Host) public var recognized: Bool {
        first.recognized && second.recognized
    }

    /// Failed when either child has failed.
    @_spi(Host) public var failed: Bool {
        first.failed || second.failed
    }

    /// Delivers the event to both children.
    @_spi(Host) public mutating func process(_ event: PointerEvent) {
        first.process(event)
        second.process(event)
    }
}
