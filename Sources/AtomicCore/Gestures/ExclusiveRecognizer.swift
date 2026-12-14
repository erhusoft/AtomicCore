/// `ExclusiveGesture`: the first child has priority. The second child is recognized only when the first has failed
/// [O, FASE1 inventory: composition gestures live in core; D4 in DISENO-C11].
@_spi(Host) public struct ExclusiveRecognizer<First: GestureRecognizing, Second: GestureRecognizing>: GestureRecognizing {
    /// The child with priority.
    @_spi(Host) public var first: First
    /// The child that takes over when the first fails.
    @_spi(Host) public var second: Second

    /// Creates an exclusive gesture.
    @_spi(Host) public init(first: First, second: Second) {
        self.first = first
        self.second = second
    }

    /// Recognized when the first child is, or when the first has failed and the second is recognized.
    @_spi(Host) public var recognized: Bool {
        first.recognized || (first.failed && second.recognized)
    }

    /// Failed when both children have failed.
    @_spi(Host) public var failed: Bool {
        first.failed && second.failed
    }

    /// Delivers the event to both children; the priority is applied in `recognized`.
    @_spi(Host) public mutating func process(_ event: PointerEvent) {
        first.process(event)
        second.process(event)
    }
}
