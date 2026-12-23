import Foundation

// MARK: - TimelineSchedule

/// A schedule that emits a sequence of dates controlling view updates over time.
public protocol TimelineSchedule {
    typealias Mode = TimelineScheduleMode

    associatedtype Entries: Sequence where Self.Entries.Element == Date

    /// Computes the sequence of dates starting from the given date.
    func entries(from startDate: Date, mode: Self.Mode) -> Self.Entries
}

extension TimelineSchedule where Self == PeriodicTimelineSchedule {
    /// A periodic schedule that emits dates at a fixed interval.
    public static func periodic(from startDate: Date, by interval: TimeInterval) -> PeriodicTimelineSchedule {
        PeriodicTimelineSchedule(from: startDate, by: interval)
    }
}

extension TimelineSchedule where Self == EveryMinuteTimelineSchedule {
    /// A schedule that emits dates on minute boundaries.
    public static var everyMinute: EveryMinuteTimelineSchedule {
        EveryMinuteTimelineSchedule()
    }
}

extension TimelineSchedule {
    /// An explicit timeline schedule from an arbitrary sequence of dates.
    public static func explicit<S: Sequence>(_ dates: S) -> ExplicitTimelineSchedule<S>
    where Self == ExplicitTimelineSchedule<S>, S.Element == Date {
        ExplicitTimelineSchedule(dates)
    }
}

// MARK: - _VAlignment

/// Internal vertical alignment primitives used for layout alignment calculations.
public enum _VAlignment: Hashable, Sendable {
    case top
    case center
    case bottom
}

// MARK: - SystemFormatStyle

/// Standard system formatting markers for date, time, and currency.
public enum SystemFormatStyle: Sendable {
    // Namespace marker enum conforming to Sendable
}
