/// A recognizer that receives pointer events and reports whether it recognized or failed [O, FASE4 §1; D4 in
/// DISENO-C11]. Composition gestures are built from these.
@_spi(Host) public protocol GestureRecognizing {
    /// Whether the gesture has been recognized.
    var recognized: Bool { get }
    /// Whether the gesture can no longer be recognized.
    var failed: Bool { get }
    /// Feeds one pointer event.
    mutating func process(_ event: PointerEvent)
}
