import Foundation

/// The two continuous trackpad gestures that a host can deliver.
public enum _TrackpadGestureKind: Hashable, Sendable {
    case magnification
    case rotation
}

@_spi(Host) public enum _TrackpadGesturePhase: Sendable {
    case began, changed, ended, cancelled
}

/// A step of a trackpad gesture, for the view it began on.
struct TrackpadEvent {
    let kind: _TrackpadGestureKind
    let phase: _TrackpadGesturePhase
    let delta: Double
    let time: Double
    let startLocation: LayoutPoint
    let startAnchor: UnitPoint
}

/// What a trackpad gesture has done since it began: the magnification, or the angle in degrees.
public struct _TrackpadSample: Sendable {
    public let value: Double
    /// How much the value changes in a second.
    public let velocity: Double
    public let time: Double
    /// Where it began in the view, and as a part of its size.
    public let startLocation: LayoutPoint
    public let startAnchor: UnitPoint

    public var date: Date { Date(timeIntervalSinceNow: time - ProcessInfo.processInfo.systemUptime) }
}
