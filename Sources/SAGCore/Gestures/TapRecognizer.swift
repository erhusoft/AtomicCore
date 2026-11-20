/// Recognizes a tap: a press and release close to where the press started, within a time limit [D4 in DISENO-C11].
///
/// The thresholds are provisional [?]: Apple's values are not measured yet. A movement beyond `maximumTravel` cancels the
/// tap for good.
@_spi(Host) public struct TapRecognizer: GestureRecognizing, Sendable {
    /// Largest distance, in points, the pointer may travel and still be a tap [?].
    @_spi(Host) public var maximumTravel: Double = 10
    /// Longest time, in seconds, between press and release [?].
    @_spi(Host) public var maximumDuration: Double = 0.5

    private var pressedAt: LayoutPoint?
    private var pressTime: Double = 0
    private var cancelled = false
    private var ended = false

    /// Whether a tap has been recognized.
    @_spi(Host) public private(set) var recognized = false

    /// Whether the tap can no longer be recognized: it was cancelled, or released without being a tap.
    @_spi(Host) public var failed: Bool { cancelled || (ended && !recognized) }

    /// Creates a tap recognizer.
    @_spi(Host) public init() {}

    /// Feeds one event to the recognizer.
    @_spi(Host) public mutating func process(_ event: PointerEvent) {
        switch event {
        case let .down(point, time):
            pressedAt = point
            pressTime = time
        case let .move(point, _):
            guard let start = pressedAt else { return }
            if distance(start, point) > maximumTravel { cancelled = true }
        case let .up(point, time):
            ended = true
            guard let start = pressedAt, !cancelled else { return }
            if distance(start, point) <= maximumTravel && time - pressTime <= maximumDuration {
                recognized = true
            }
        }
    }

    private func distance(_ a: LayoutPoint, _ b: LayoutPoint) -> Double {
        let dx = a.x - b.x
        let dy = a.y - b.y
        return (dx * dx + dy * dy).squareRoot()
    }
}
