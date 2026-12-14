import Foundation

/// The phase of a transition applied to a view (`SwiftUI.TransitionPhase`).
public enum TransitionPhase: Hashable, Sendable {
    /// The view is entering the hierarchy.
    case willAppear

    /// The view is in its normal resting state.
    case identity

    /// The view is leaving the hierarchy.
    case didDisappear

    /// Whether the view is in its identity phase.
    public var isIdentity: Bool {
        self == .identity
    }

    /// The numeric value corresponding to the transition phase.
    public var value: Double {
        switch self {
        case .willAppear: return -1.0
        case .identity: return 0.0
        case .didDisappear: return 1.0
        }
    }
}

/// The phase of a scrolling view or interaction (`SwiftUI.ScrollPhase`).
public enum ScrollPhase: Hashable, Sendable {
    /// The scrolling view is at rest and not moving.
    case idle

    /// The scrolling view is being tracked/dragged by direct interaction.
    case interacting

    /// The scrolling view is decelerating with inertial velocity.
    case decelerating

    /// The scrolling view is actively animating toward a target offset.
    case animating

    /// Whether the scroll view is currently moving.
    public var isScrolling: Bool {
        switch self {
        case .idle: return false
        case .interacting, .decelerating, .animating: return true
        }
    }
}

/// The mode for scheduling timeline updates (`SwiftUI.TimelineScheduleMode`).
public enum TimelineScheduleMode: CaseIterable, Hashable, Sendable {
    /// Normal pacing for continuous timeline updates.
    case normal

    /// Low frequency timeline updates (e.g. power saving).
    case lowFrequency
}
