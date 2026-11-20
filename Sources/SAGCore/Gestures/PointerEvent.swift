/// A pointer event delivered to gesture recognizers, with the host time [D5 in DISENO-C11: time comes from the host].
@_spi(Host) public enum PointerEvent: Equatable, Sendable {
    /// The pointer went down at `point`.
    case down(LayoutPoint, time: Double)
    /// The pointer moved to `point`.
    case move(LayoutPoint, time: Double)
    /// The pointer went up at `point`.
    case up(LayoutPoint, time: Double)
}
