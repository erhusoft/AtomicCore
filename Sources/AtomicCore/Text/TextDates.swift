import Foundation
import AtomicFoundationAdditions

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

// MARK: - What changes by itself in texts

/// What a text shows that is worked out where it is drawn: for its locale, its calendar and the time it is.
final class LiveText: Equatable, @unchecked Sendable {
    enum Source {
        case date(Date, Text.DateStyle)
        case timer(ClosedRange<Date>, pause: Date?, countsDown: Bool, showsHours: Bool)
        case interval(Date, Date)
        case format(LiveFormat)
        case localized(LocalizedStringKey, table: String?, bundle: Bundle?)
        /// The name of a color as it is where the text is.
        case colorName(Color)
        case resource(LocalizedStringResource)
    }
    let source: Source

    init(_ source: Source) { self.source = source }

    static func == (lhs: LiveText, rhs: LiveText) -> Bool {
        if lhs === rhs { return true }
        switch (lhs.source, rhs.source) {
        case let (.date(a, style), .date(b, other)): return a == b && style == other
        case let (.timer(a, pause, down, hours), .timer(b, otherPause, otherDown, otherHours)):
            return a == b && pause == otherPause && down == otherDown && hours == otherHours
        case let (.interval(a, b), .interval(c, d)): return a == c && b == d
        case let (.format(a), .format(b)): return a.identity == b.identity
        case let (.colorName(a), .colorName(b)): return a == b
        case let (.localized(a, table, bundle), .localized(b, otherTable, otherBundle)):
            return a == b && table == otherTable && bundle == otherBundle
        case let (.resource(a), .resource(b)): return a == b
        default: return false
        }
    }

    /// The text at `now`, without the modifiers of the one that shows it.
    func text(locale: Locale, calendar: Calendar, timeZone: TimeZone, now: Date) -> Text {
        var calendar = calendar
        calendar.locale = locale
        calendar.timeZone = timeZone
        switch source {
        case let .date(date, style):
            return Text(verbatim: Self.string(date, style, locale: locale, calendar: calendar, now: now))
        case let .timer(interval, pause, countsDown, showsHours):
            let now = min(max(pause ?? now, interval.lowerBound), interval.upperBound)
            // Counting down, the last second is over when nothing is left of it.
            let seconds = countsDown ? interval.upperBound.timeIntervalSince(now).rounded(.up)
                : now.timeIntervalSince(interval.lowerBound).rounded(.down)
            return Text(verbatim: Self.clock(Int(seconds), showsHours: showsHours)).monospacedDigit()
        case let .interval(start, end):
            return Text(verbatim: Self.interval(start, end, locale: locale, calendar: calendar))
        case .format(let format):
            return format.text(locale, calendar, timeZone, now)
        case .colorName(let color):
            return Text(verbatim: color.accessibilityName)
        case let .localized(key, table, bundle):
            return key.text(locale: locale, table: table, bundle: bundle)
        case .resource(var resource):
            resource.locale = locale
            return Text(verbatim: String(localized: resource))
        }
    }

    /// Whether the time and the calendar change nothing.
    var dependsOnlyOnLocale: Bool {
        switch source {
        case .localized: true
        case .format(let format): format.next == nil
        case .date, .timer, .interval, .colorName: false
        case .resource: true
        }
    }

    /// When it will show something else, or `nil` when it stays as it is.
    func nextChange(after now: Date) -> Date? {
        func second(from start: Date) -> Date {
            let elapsed = now.timeIntervalSince(start)
            return start.addingTimeInterval((elapsed + 0.001).rounded(.down) + 1)
        }
        switch source {
        case let .date(date, style):
            switch style {
            case .timer: return second(from: date)
            case .relative, .offset:
                // Beyond an hour only the minutes are shown.
                let elapsed = now.timeIntervalSince(date)
                guard abs(elapsed) >= 3600 else { return second(from: date) }
                return date.addingTimeInterval((((elapsed + 0.001) / 60).rounded(.down) + 1) * 60)
            default: return nil
            }
        case let .timer(interval, pause, _, _):
            guard pause == nil, now < interval.upperBound else { return nil }
            return max(interval.lowerBound, second(from: interval.lowerBound))
        case .format(let format): return format.next?(now)
        case .interval, .localized, .colorName: return nil
        case .resource: return nil
        }
    }

    /// The hours, minutes and seconds in `total`, such as "1:05" or "1:06:40".
    static func clock(_ total: Int, showsHours: Bool = true) -> String {
        let hours = showsHours ? total / 3600 : 0
        let minutes = total / 60 - hours * 60
        let seconds = String(format: "%02d", total % 60)
        return hours > 0 ? "\(hours):" + String(format: "%02d", minutes) + ":" + seconds : "\(minutes):" + seconds
    }

    /// `date` as `style` shows it at `now`.
    static func string(_ date: Date, _ style: Text.DateStyle, locale: Locale, calendar: Calendar, now: Date) -> String {
        switch style {
        case .time, .date:
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.calendar = calendar
            formatter.timeZone = calendar.timeZone
            formatter.dateStyle = style == .date ? .long : .none
            formatter.timeStyle = style == .time ? .short : .none
            return formatter.string(from: date)
        case .relative, .offset:
            let seconds = date.timeIntervalSince(now)
            let formatter = DateComponentsFormatter()
            formatter.calendar = calendar
            formatter.unitsStyle = style == .relative ? .short : .full
            formatter.maximumUnitCount = style == .relative ? 2 : 1
            formatter.allowedUnits = [.year, .month, .day, .hour, .minute, .second]
            let amount = formatter.string(from: abs(seconds).rounded(.down)) ?? ""
            guard style == .offset else { return amount }
            // How far the present is from the date: before it, or after it.
            return (seconds > 0 ? minus(in: locale) : "+") + amount
        default:
            // A timer: the time to or since the date, in hours, minutes and seconds.
            return clock(Int(abs(date.timeIntervalSince(now)).rounded(.down)))
        }
    }

    static func minus(in locale: Locale) -> String {
        locale.language.languageCode?.identifier == "en" ? "\u{2212}" : "-"
    }

    /// From `start` to `end`: their times in a day, or else their days.
    private static func interval(_ start: Date, _ end: Date, locale: Locale, calendar: Calendar) -> String {
        let sameDay = calendar.isDate(start, inSameDayAs: end)
        if sameDay {
            let formatter = DateIntervalFormatter()
            formatter.locale = locale
            formatter.calendar = calendar
            formatter.timeZone = calendar.timeZone
            formatter.dateTemplate = "jmm"
            // There are no thin spaces around the dash in a text.
            return formatter.string(from: start, to: end).replacingOccurrences(of: "\u{2009}", with: "")
        }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate(sameDay ? "jmm" : "MMMd")
        return formatter.string(from: start) + (sameDay ? "–" : " – ") + formatter.string(from: end)
    }
}

/// A value and the style it is shown in.
struct LiveFormat {
    let identity: AnyHashable
    let text: (Locale, Calendar, TimeZone, Date) -> Text
    /// When the style shows something else.
    let next: ((Date) -> Date?)?
}

/// The present, in the form a format takes (`SwiftUI.TimeDataSource`).
public struct TimeDataSource<Value> {
    let value: (Date) -> Value
    /// When the present gives `value`.
    let date: (Value) -> Date
    let identity: AnyHashable
}

extension TimeDataSource: @unchecked Sendable where Value: Sendable {}

extension TimeDataSource where Value == Date {
    public static var currentDate: TimeDataSource<Date> { .init(value: { $0 }, date: { $0 }, identity: "current") }
}

extension TimeDataSource where Value == Range<Date> {
    /// From the present to `date`.
    public static func dateRange(endingAt date: Date) -> TimeDataSource<Range<Date>> {
        .init(value: { min($0, date)..<date }, date: { $0.lowerBound }, identity: ["to", date] as [AnyHashable])
    }
    /// From `date` to the present.
    public static func dateRange(startingAt date: Date) -> TimeDataSource<Range<Date>> {
        .init(value: { date..<max(date, $0) }, date: { $0.upperBound }, identity: ["from", date] as [AnyHashable])
    }
}

extension TimeDataSource where Value == Duration {
    /// How long it is since `date`.
    public static func durationOffset(to date: Date) -> TimeDataSource<Duration> {
        .init(value: { .seconds($0.timeIntervalSince(date)) },
              date: { date.addingTimeInterval($0 / .seconds(1)) }, identity: ["offset", date] as [AnyHashable])
    }
}

/// A style whose digits all have the same width, so that they stay in place while they change.
protocol MonospacedDigitFormat {}

extension Text {
    /// A text that shows `date` as `style` says, in the locale, calendar and time zone of where it is drawn
    /// (`SwiftUI.Text.init(_:style:)`). Relative, offset and timer styles go on with the time.
    public init(_ date: Date, style: DateStyle) {
        self.init(live: .date(date, style))
    }

    /// A text that shows `input` formatted by `format` (`SwiftUI.Text.init(_:format:)`).
    public init<F: FormatStyle>(_ input: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == String {
        nonisolated(unsafe) let input = input
        self.init(verbatim: format.format(input))
        // The style takes the locale of where the text is drawn, when it is another one.
        live = LiveText(.format(LiveFormat(identity: [AnyHashable(format), AnyHashable(rawString)], text: { locale, _, _, _ in
            Text(verbatim: (locale == .current ? format : format.locale(locale)).format(input))
        }, next: nil)))
    }

    public init<F: FormatStyle>(_ input: F.FormatInput, format: F)
    where F.FormatInput: Equatable, F.FormatOutput == AttributedString {
        nonisolated(unsafe) let input = input
        self.init(live: .format(LiveFormat(
            identity: [AnyHashable(format), AnyHashable(format.format(input))],
            text: { locale, _, _, _ in Text((locale == .current ? format : format.locale(locale)).format(input)) },
            next: nil)))
    }

    /// A text that shows the present as `format` says (`SwiftUI.Text.init(_:format:)` for `TimeDataSource`).
    public init<V, F: DiscreteFormatStyle>(_ source: TimeDataSource<V>, format: F)
    where V == F.FormatInput, F.FormatOutput == AttributedString {
        self.init(live: .format(Self.live(source, format) { Text($0) }))
    }

    @_disfavoredOverload
    public init<V, F: DiscreteFormatStyle>(_ source: TimeDataSource<V>, format: F)
    where V == F.FormatInput, F.FormatOutput == String {
        self.init(live: .format(Self.live(source, format) { Text(verbatim: $0) }))
    }

    private static func live<V, F: DiscreteFormatStyle>(
        _ source: TimeDataSource<V>, _ format: F, _ show: @escaping (F.FormatOutput) -> Text
    ) -> LiveFormat where V == F.FormatInput {
        LiveFormat(identity: [AnyHashable(format), source.identity], text: { locale, _, _, now in
            let text = show((locale == .current ? format : format.locale(locale)).format(source.value(now)))
            return format is any MonospacedDigitFormat ? text.monospacedDigit() : text
        }, next: { now in
            format.discreteInput(after: source.value(now)).map(source.date)
        })
    }

    /// A text that shows `subject` as `formatter` says (`SwiftUI.Text.init(_:formatter:)`).
    public init<Subject: ReferenceConvertible>(_ subject: Subject, formatter: Formatter) {
        self.init(verbatim: describe(subject, formatter))
    }

    public init<Subject: NSObject>(_ subject: Subject, formatter: Formatter) {
        self.init(verbatim: describe(subject, formatter))
    }

    /// A text that shows from when to when `dates` go (`SwiftUI.Text.init(_:)`).
    public init(_ dates: ClosedRange<Date>) {
        self.init(live: .interval(dates.lowerBound, dates.upperBound))
    }

    public init(_ interval: DateInterval) {
        self.init(live: .interval(interval.start, interval.end))
    }

    /// A text that counts the seconds of an interval (`SwiftUI.Text.init(timerInterval:pauseTime:countsDown:showsHours:)`).
    public init(timerInterval: ClosedRange<Date>, pauseTime: Date? = nil, countsDown: Bool = true, showsHours: Bool = true) {
        self.init(live: .timer(timerInterval, pause: pauseTime, countsDown: countsDown, showsHours: showsHours))
    }

    init(live source: LiveText.Source) {
        let content = LiveText(source)
        self = content.text(locale: .current, calendar: .current, timeZone: .current, now: Date())
        live = content
    }

    /// Whether it, or a part of it, is worked out where it is drawn.
    var isLive: Bool {
        if live != nil { return true }
        guard case let .combined(first, second) = storage else { return false }
        return first.isLive || second.isLive
    }

    /// This text with what it shows worked out for `values`, at `now`.
    func updating(in values: EnvironmentValues, at now: Date) -> Text {
        var copy = self
        if let live {
            // Nothing else than the locale changes what these show, and they were made for the current one.
            if case .colorName(let color) = live.source {
                copy.storage = .verbatim(color.resolved(in: values).accessibilityName)
            } else if !live.dependsOnlyOnLocale || values.locale != .current {
                let text = live.text(locale: values.locale, calendar: values.calendar, timeZone: values.timeZone, now: now)
                if case .verbatim = text.storage {
                    copy.storage = text.storage
                } else {
                    // Its parts keep their own modifiers under those of this text.
                    var inner = text
                    inner.live = nil
                    copy.storage = .combined(inner, Text(verbatim: ""))
                }
            }
        }
        if case let .combined(first, second) = copy.storage, first.isLive || second.isLive {
            copy.storage = .combined(first.updating(in: values, at: now), second.updating(in: values, at: now))
        }
        return copy
    }

    /// When it will show something else, or `nil` when it stays as it is.
    func nextChange(after now: Date) -> Date? {
        var next = live?.nextChange(after: now)
        if case let .combined(first, second) = storage {
            for part in [first, second] {
                if let date = part.nextChange(after: now) { next = min(next ?? date, date) }
            }
        }
        return next
    }
}

// MARK: - Formats of dates relative to others

extension SystemFormatStyle {
    /// Formats a date as how far it is from another, such as "2 hours, 5 minutes" (`SwiftUI.SystemFormatStyle.DateOffset`).
    public struct DateOffset: DiscreteFormatStyle, Sendable, Hashable {
        public var anchor: Date
        public var locale: Locale = .current
        public var calendar: Calendar = .current
        var allowedFields: Set<Date.ComponentsFormatStyle.Field>
        var maxFieldCount: Int
        var sign: NumberFormatStyleConfiguration.SignDisplayStrategy

        public init(
            to anchor: Date,
            allowedFields: Set<Date.ComponentsFormatStyle.Field> = [.year, .month, .week, .day, .hour, .minute, .second],
            maxFieldCount: Int = 2, sign: NumberFormatStyleConfiguration.SignDisplayStrategy = .automatic
        ) {
            self.anchor = anchor
            self.allowedFields = allowedFields
            self.maxFieldCount = maxFieldCount
            self.sign = sign
        }

        public init(anchor: Date) { self.init(to: anchor) }

        public func format(_ input: Date) -> AttributedString {
            var calendar = calendar
            calendar.locale = locale
            // From the largest unit that fits, as many as asked for; what is left over is dropped.
            let order: [(Date.ComponentsFormatStyle.Field, Calendar.Component, Double)] = [
                (.year, .year, 365 * 86400), (.month, .month, 30 * 86400), (.week, .weekOfMonth, 7 * 86400),
                (.day, .day, 86400), (.hour, .hour, 3600), (.minute, .minute, 60), (.second, .second, 1)]
            let allowed = order.filter { allowedFields.contains($0.0) }
            let (start, end) = (min(anchor, input), max(anchor, input))
            let amounts = calendar.dateComponents(Set(allowed.map(\.1)), from: start, to: end)
            let first = allowed.firstIndex { (amounts.value(for: $0.1) ?? 0) > 0 } ?? max(0, allowed.count - 1)
            let shown = allowed[first...].prefix(max(1, maxFieldCount))
            var kept = DateComponents()
            for field in shown { kept.setValue(amounts.value(for: field.1), for: field.1) }
            let rounded = calendar.date(byAdding: kept, to: start) ?? end
            #if canImport(Darwin)
            let style = Date.ComponentsFormatStyle(
                style: .wide, locale: locale, calendar: calendar, fields: Set(shown.map(\.0)))
            let text = style.format(start..<rounded)
            #else
            // The Foundation of Windows has `Date.ComponentsFormatStyle` without a way to make one; this formatter writes
            // the same text but in a few cases of months and weeks, which the style counts again on its own.
            let formatter = DateComponentsFormatter()
            formatter.calendar = calendar
            formatter.unitsStyle = .full
            formatter.allowedUnits = NSCalendar.Unit(shown.map { field -> NSCalendar.Unit in
                switch field.1 {
                case .year: .year
                case .month: .month
                case .weekOfMonth: .weekOfMonth
                case .day: .day
                case .hour: .hour
                case .minute: .minute
                default: .second
                }
            })
            let text = formatter.string(from: start, to: rounded) ?? ""
            #endif
            let mark: String
            if sign == .never {
                mark = ""
            } else if input < anchor {
                mark = LiveText.minus(in: locale)
            } else {
                mark = sign == .always() || (sign == .always(includingZero: false) && input > anchor) ? "+" : ""
            }
            return AttributedString(mark + text)
        }

        public func locale(_ locale: Locale) -> DateOffset {
            var copy = self
            copy.locale = locale
            return copy
        }

        public func calendar(_ calendar: Calendar) -> DateOffset {
            var copy = self
            copy.calendar = calendar
            return copy
        }

        /// Within a minute, hour or day it changes with the seconds; beyond, with the smallest unit shown.
        private var step: Double { allowedFields.contains(.second) ? 1 : allowedFields.contains(.minute) ? 60 : 3600 }

        public func discreteInput(after input: Date) -> Date? { SystemFormatStyle.step(after: input, from: anchor, by: step) }
        public func discreteInput(before input: Date) -> Date? { SystemFormatStyle.step(before: input, from: anchor, by: step) }
        public func input(after input: Date) -> Date? { SystemFormatStyle.input(after: input) }
        public func input(before input: Date) -> Date? { SystemFormatStyle.input(before: input) }
    }

    /// Formats a date as it is seen from the one formatted, such as "in 2 hours" or "yesterday"
    /// (`SwiftUI.SystemFormatStyle.DateReference`).
    public struct DateReference: DiscreteFormatStyle, Sendable, Hashable {
        public var targetDate: Date
        public var locale: Locale = .current
        public var calendar: Calendar = .current
        var allowedFields: Set<Date.RelativeFormatStyle.Field>
        var maxFieldCount: Int
        var thresholdField: Date.RelativeFormatStyle.Field

        public init(
            to date: Date, allowedFields: Set<Date.RelativeFormatStyle.Field> = [.year, .month, .day, .hour, .minute],
            maxFieldCount: Int = 2, thresholdField: Date.RelativeFormatStyle.Field = .day
        ) {
            self.targetDate = date
            self.allowedFields = allowedFields
            self.maxFieldCount = maxFieldCount
            self.thresholdField = thresholdField
        }

        public init(targetDate: Date) { self.init(to: targetDate) }

        public func format(_ referenceDate: Date) -> AttributedString {
            var calendar = calendar
            calendar.locale = locale
            let style = Date.AnchoredRelativeFormatStyle(
                anchor: targetDate, allowedFields: allowedFields, presentation: .named, unitsStyle: .wide,
                locale: locale, calendar: calendar)
            let text = style.format(referenceDate)
            return AttributedString(text == "this minute" ? "now" : text)
        }

        public func locale(_ locale: Locale) -> DateReference {
            var copy = self
            copy.locale = locale
            return copy
        }

        public func calendar(_ calendar: Calendar) -> DateReference {
            var copy = self
            copy.calendar = calendar
            return copy
        }

        public func discreteInput(after input: Date) -> Date? { SystemFormatStyle.step(after: input, from: targetDate, by: 60) }
        public func discreteInput(before input: Date) -> Date? { SystemFormatStyle.step(before: input, from: targetDate, by: 60) }
        public func input(after input: Date) -> Date? { SystemFormatStyle.input(after: input) }
        public func input(before input: Date) -> Date? { SystemFormatStyle.input(before: input) }
    }

    /// Formats a date as the time since another, such as "00:05.25" (`SwiftUI.SystemFormatStyle.Stopwatch`).
    public struct Stopwatch: DiscreteFormatStyle, MonospacedDigitFormat, Sendable, Hashable {
        var startDate: Date
        var clock: Clock
        var locale: Locale = .current

        public init(startingAt startDate: Date, showsHours: Bool = true, maxFieldCount: Int = 4,
                    maxPrecision: Duration = .milliseconds(10)) {
            self.startDate = startDate
            clock = Clock(showsHours: showsHours, maxFieldCount: maxFieldCount, maxPrecision: maxPrecision)
        }

        public func format(_ input: Date) -> AttributedString {
            AttributedString(clock.string(max(0, input.timeIntervalSince(startDate)), padded: true, locale: locale))
        }

        public func locale(_ locale: Locale) -> Stopwatch {
            var copy = self
            copy.locale = locale
            return copy
        }

        public func discreteInput(after input: Date) -> Date? {
            input < startDate ? startDate : SystemFormatStyle.step(after: input, from: startDate, by: clock.step)
        }
        public func discreteInput(before input: Date) -> Date? {
            input <= startDate ? nil : SystemFormatStyle.step(before: input, from: startDate, by: clock.step)
        }
        public func input(after input: Date) -> Date? { SystemFormatStyle.input(after: input) }
        public func input(before input: Date) -> Date? { SystemFormatStyle.input(before: input) }
    }

    /// Formats a date as the time left of an interval, or gone by in it, such as "1:05" (`SwiftUI.SystemFormatStyle.Timer`).
    public struct Timer: DiscreteFormatStyle, MonospacedDigitFormat, Sendable, Hashable {
        var interval: Range<Date>
        var countsDown: Bool
        var clock: Clock
        var locale: Locale = .current

        public init(countingDownIn interval: Range<Date>, showsHours: Bool = true, maxFieldCount: Int = 3,
                    maxPrecision: Duration = .seconds(1)) {
            self.interval = interval
            countsDown = true
            clock = Clock(showsHours: showsHours, maxFieldCount: maxFieldCount, maxPrecision: maxPrecision)
        }

        public init(countingUpIn interval: Range<Date>, showsHours: Bool = true, maxFieldCount: Int = 3,
                    maxPrecision: Duration = .seconds(1)) {
            self.init(countingDownIn: interval, showsHours: showsHours, maxFieldCount: maxFieldCount, maxPrecision: maxPrecision)
            countsDown = false
        }

        public func format(_ input: Date) -> AttributedString {
            let date = min(max(input, interval.lowerBound), interval.upperBound)
            var seconds = countsDown ? interval.upperBound.timeIntervalSince(date) : date.timeIntervalSince(interval.lowerBound)
            // Counting down, what has begun is still there.
            if countsDown { seconds = (seconds / clock.step - 1e-6).rounded(.up) * clock.step }
            return AttributedString(clock.string(max(0, seconds), padded: false, locale: locale))
        }

        public func locale(_ locale: Locale) -> Timer {
            var copy = self
            copy.locale = locale
            return copy
        }

        private var origin: Date { countsDown ? interval.upperBound : interval.lowerBound }

        public func discreteInput(after input: Date) -> Date? {
            guard input < interval.upperBound else { return nil }
            return max(interval.lowerBound, SystemFormatStyle.step(after: input, from: origin, by: clock.step))
        }
        public func discreteInput(before input: Date) -> Date? {
            guard input > interval.lowerBound else { return nil }
            return min(interval.upperBound, SystemFormatStyle.step(before: input, from: origin, by: clock.step))
        }
        public func input(after input: Date) -> Date? { SystemFormatStyle.input(after: input) }
        public func input(before input: Date) -> Date? { SystemFormatStyle.input(before: input) }
    }

    /// How a time is written with colons.
    struct Clock: Hashable, Codable, Sendable {
        var showsHours: Bool
        var maxFieldCount: Int
        var maxPrecision: Duration

        /// The seconds between two times written differently.
        var step: Double { min(1, max(0.001, maxPrecision / .seconds(1))) }

        func string(_ time: Double, padded: Bool, locale: Locale) -> String {
            let time = (time / step + 1e-6).rounded(.down) * step
            let total = Int(time + 1e-6)
            let hours = showsHours ? total / 3600 : 0
            var fields: [String] = []
            func add(_ value: Int, first: Bool) { fields.append(first && !padded ? "\(value)" : String(format: "%02d", value)) }
            if hours > 0 { add(hours, first: true) }
            add(total / 60 - hours * 60, first: hours == 0)
            add(total % 60, first: false)
            let hasFraction = step < 1 && maxFieldCount > fields.count
            var text = fields.prefix(max(1, maxFieldCount)).joined(separator: ":")
            if hasFraction {
                let digits = step >= 0.1 ? 1 : step >= 0.01 ? 2 : 3
                let scale = [1: 10.0, 2: 100, 3: 1000][digits]!
                let fraction = Int((time - Double(total)) * scale + 1e-3)
                text += (locale.decimalSeparator ?? ".") + String(format: "%0\(digits)d", max(0, fraction))
            }
            return text
        }
    }

    static func step(after input: Date, from origin: Date, by step: Double) -> Date {
        let count = (input.timeIntervalSince(origin) / step + 1e-4).rounded(.down) + 1
        return origin.addingTimeInterval(count * step)
    }
    static func step(before input: Date, from origin: Date, by step: Double) -> Date {
        let count = (input.timeIntervalSince(origin) / step - 1e-4).rounded(.up) - 1
        return origin.addingTimeInterval(count * step)
    }
    static func input(after input: Date) -> Date {
        Date(timeIntervalSinceReferenceDate: input.timeIntervalSinceReferenceDate.nextUp)
    }
    static func input(before input: Date) -> Date {
        Date(timeIntervalSinceReferenceDate: input.timeIntervalSinceReferenceDate.nextDown)
    }
}

extension FormatStyle where Self == SystemFormatStyle.DateOffset {
    /// Formats a date as how far it is from `anchor`.
    public static func offset(
        to anchor: Date,
        allowedFields: Set<Date.ComponentsFormatStyle.Field> = [.year, .month, .day, .hour, .minute, .second],
        maxFieldCount: Int = 2, sign: NumberFormatStyleConfiguration.SignDisplayStrategy = .automatic
    ) -> SystemFormatStyle.DateOffset {
        .init(to: anchor, allowedFields: allowedFields, maxFieldCount: maxFieldCount, sign: sign)
    }
}

extension FormatStyle where Self == SystemFormatStyle.DateReference {
    /// Formats `date` as it is seen from the date formatted.
    public static func reference(
        to date: Date, allowedFields: Set<Date.RelativeFormatStyle.Field> = [.year, .month, .day, .hour, .minute],
        maxFieldCount: Int = 2, thresholdField: Date.RelativeFormatStyle.Field = .day
    ) -> SystemFormatStyle.DateReference {
        .init(to: date, allowedFields: allowedFields, maxFieldCount: maxFieldCount, thresholdField: thresholdField)
    }
}

extension DiscreteFormatStyle where Self == SystemFormatStyle.DateOffset {
    /// Formats a date as how far it is from `anchor`.
    public static func offset(
        to anchor: Date,
        allowedFields: Set<Date.ComponentsFormatStyle.Field> = [.year, .month, .day, .hour, .minute, .second],
        maxFieldCount: Int = 2, sign: NumberFormatStyleConfiguration.SignDisplayStrategy = .automatic
    ) -> SystemFormatStyle.DateOffset {
        .init(to: anchor, allowedFields: allowedFields, maxFieldCount: maxFieldCount, sign: sign)
    }
}

extension DiscreteFormatStyle where Self == SystemFormatStyle.DateReference {
    /// Formats `date` as it is seen from the date formatted.
    public static func reference(
        to date: Date, allowedFields: Set<Date.RelativeFormatStyle.Field> = [.year, .month, .day, .hour, .minute],
        maxFieldCount: Int = 2, thresholdField: Date.RelativeFormatStyle.Field = .day
    ) -> SystemFormatStyle.DateReference {
        .init(to: date, allowedFields: allowedFields, maxFieldCount: maxFieldCount, thresholdField: thresholdField)
    }
}

extension DiscreteFormatStyle where Self == SystemFormatStyle.Stopwatch {
    public static func stopwatch(
        startingAt startDate: Date, showsHours: Bool = true, maxFieldCount: Int = 4,
        maxPrecision: Duration = .milliseconds(10)
    ) -> SystemFormatStyle.Stopwatch {
        .init(startingAt: startDate, showsHours: showsHours, maxFieldCount: maxFieldCount, maxPrecision: maxPrecision)
    }
}

extension DiscreteFormatStyle where Self == SystemFormatStyle.Timer {
    public static func timer(
        countingDownIn interval: Range<Date>, showsHours: Bool = true, maxFieldCount: Int = 3,
        maxPrecision: Duration = .seconds(1)
    ) -> SystemFormatStyle.Timer {
        .init(countingDownIn: interval, showsHours: showsHours, maxFieldCount: maxFieldCount, maxPrecision: maxPrecision)
    }
    public static func timer(
        countingUpIn interval: Range<Date>, showsHours: Bool = true, maxFieldCount: Int = 3,
        maxPrecision: Duration = .seconds(1)
    ) -> SystemFormatStyle.Timer {
        .init(countingUpIn: interval, showsHours: showsHours, maxFieldCount: maxFieldCount, maxPrecision: maxPrecision)
    }
}
