import Foundation

// MARK: - Locale, calendar and time zone

private struct LocaleKey: EnvironmentKey { static var defaultValue: Locale { .current } }
private struct CalendarKey: EnvironmentKey { static var defaultValue: Calendar { .current } }
private struct TimeZoneKey: EnvironmentKey { static var defaultValue: TimeZone { .current } }

extension EnvironmentValues {
    /// The locale texts are formatted for (`SwiftUI.EnvironmentValues.locale`).
    public var locale: Locale {
        get { self[LocaleKey.self] }
        set { self[LocaleKey.self] = newValue }
    }

    /// The calendar dates are shown in (`SwiftUI.EnvironmentValues.calendar`).
    public var calendar: Calendar {
        get { self[CalendarKey.self] }
        set { self[CalendarKey.self] = newValue }
    }

    /// The time zone dates are shown in (`SwiftUI.EnvironmentValues.timeZone`).
    public var timeZone: TimeZone {
        get { self[TimeZoneKey.self] }
        set { self[TimeZoneKey.self] = newValue }
    }
}

// MARK: - Dates in texts

/// A date a text shows, formatted with the locale, calendar and time zone of where it is drawn.
struct _TextDate: Equatable, Sendable {
    let date: Date
    let style: Text.DateStyle

    /// The date as `style` shows it at `now`.
    func string(locale: Locale, calendar: Calendar, timeZone: TimeZone, now: Date = Date()) -> String {
        var calendar = calendar
        calendar.locale = locale
        calendar.timeZone = timeZone
        switch style {
        case .time, .date:
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.calendar = calendar
            formatter.timeZone = timeZone
            formatter.dateStyle = style == .date ? .long : .none
            formatter.timeStyle = style == .time ? .short : .none
            return formatter.string(from: date)
        case .relative, .offset:
            let seconds = date.timeIntervalSince(now)
            #if canImport(Darwin)
            let formatter = DateComponentsFormatter()
            formatter.calendar = calendar
            formatter.unitsStyle = style == .relative ? .short : .full
            formatter.maximumUnitCount = style == .relative ? 2 : 1
            formatter.allowedUnits = [.year, .month, .day, .hour, .minute, .second]
            let amount = formatter.string(from: abs(seconds).rounded(.down)) ?? ""
            #else
            let amount = Duration.seconds(abs(seconds).rounded(.down)).formatted(
                .units(allowed: [.days, .hours, .minutes, .seconds],
                       width: style == .relative ? .abbreviated : .wide,
                       maximumUnitCount: style == .relative ? 2 : 1).locale(locale)
            )
            #endif
            guard style == .offset else { return amount }
            return (seconds < 0 ? "-" : "+") + amount
        default:
            // A timer: the time to or since the date, in hours, minutes and seconds.
            let total = Int(abs(date.timeIntervalSince(now)).rounded(.down))
            let (hours, minutes, seconds) = (total / 3600, total / 60 % 60, total % 60)
            let tail = String(format: "%02d", seconds)
            return hours > 0 ? "\(hours):" + String(format: "%02d", minutes) + ":\(tail)" : "\(minutes):\(tail)"
        }
    }
}

extension Text {
    /// A text that shows `date` as `style` says, in the locale, calendar and time zone of where it is drawn
    /// (`SwiftUI.Text.init(_:style:)`). Relative, offset and timer styles are worked out when the text is drawn.
    public init(_ date: Date, style: DateStyle) {
        let content = _TextDate(date: date, style: style)
        self.init(verbatim: content.string(locale: .current, calendar: .current, timeZone: .current))
        self.date = content
    }

    /// A text that shows `input` formatted by `format` (`SwiftUI.Text.init(_:format:)`).
    public init<F: FormatStyle>(_ input: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == String {
        self.init(verbatim: format.format(input))
    }

    /// This text with its date formatted for `values`.
    func formattingDate(in values: EnvironmentValues) -> Text {
        guard let date else { return self }
        var copy = self
        copy.storage = .verbatim(date.string(locale: values.locale, calendar: values.calendar, timeZone: values.timeZone))
        return copy
    }
}

// MARK: - Formats of dates relative to others

extension SystemFormatStyle {
    /// Formats a date as how far it is from `anchor`, with its sign, such as "+2 hours"
    /// (`SwiftUI.SystemFormatStyle.DateOffset`).
    public struct DateOffset: FormatStyle, Sendable, Hashable {
        public var anchor: Date
        public var locale: Locale = .current
        public var calendar: Calendar = .current

        public init(anchor: Date) {
            self.anchor = anchor
        }

        public init(to anchor: Date) {
            self.anchor = anchor
        }

        public func format(_ value: Date) -> String {
            var calendar = calendar
            calendar.locale = locale
            let date = _TextDate(date: value, style: .offset)
            return date.string(locale: locale, calendar: calendar, timeZone: calendar.timeZone, now: anchor)
        }

        public func locale(_ locale: Locale) -> DateOffset {
            var copy = self
            copy.locale = locale
            return copy
        }
    }

    /// Formats `targetDate` as it is seen from a date, such as "in 2 hours" or "3 days ago"
    /// (`SwiftUI.SystemFormatStyle.DateReference`).
    public struct DateReference: FormatStyle, Sendable, Hashable {
        public var targetDate: Date
        public var locale: Locale = .current

        public init(targetDate: Date) {
            self.targetDate = targetDate
        }

        public init(to targetDate: Date) {
            self.targetDate = targetDate
        }

        public func format(_ value: Date) -> String {
            #if canImport(Darwin)
            let formatter = RelativeDateTimeFormatter()
            formatter.locale = locale
            formatter.unitsStyle = .full
            return formatter.localizedString(for: targetDate, relativeTo: value)
            #else
            return Date.AnchoredRelativeFormatStyle(anchor: targetDate, unitsStyle: .wide, locale: locale).format(value)
            #endif
        }

        public func locale(_ locale: Locale) -> DateReference {
            var copy = self
            copy.locale = locale
            return copy
        }
    }
}

extension FormatStyle where Self == SystemFormatStyle.DateOffset {
    /// Formats a date as how far it is from `anchor`.
    public static func offset(to anchor: Date) -> SystemFormatStyle.DateOffset { .init(to: anchor) }
}

extension FormatStyle where Self == SystemFormatStyle.DateReference {
    /// Formats `date` as it is seen from the date formatted.
    public static func reference(to date: Date) -> SystemFormatStyle.DateReference { .init(to: date) }
}
