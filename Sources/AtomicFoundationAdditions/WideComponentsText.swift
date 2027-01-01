// The amounts of time between two dates in whole words, as `Date.ComponentsFormatStyle` writes them with its `wide` style.
// The Foundation of Windows has that style without a way to make one, so there the formatter of amounts writes the text.
import Foundation

extension Calendar {
    /// The amounts of `components` from `start` to `end` in whole words, such as "2 months, 1 week", as
    /// `Date.ComponentsFormatStyle` with the `wide` style writes them.
    ///
    /// On Windows, `DateComponentsFormatter` writes them: the same text, but for a few cases of months and weeks, which the
    /// style of Apple counts again on its own.
    public func _wideComponentsText(from start: Date, to end: Date, components: [Calendar.Component], locale: Locale) -> String {
        #if canImport(Darwin)
        let fields = components.map { component -> Date.ComponentsFormatStyle.Field in
            switch component {
            case .year: .year
            case .month: .month
            case .weekOfMonth, .weekOfYear: .week
            case .day: .day
            case .hour: .hour
            case .minute: .minute
            default: .second
            }
        }
        return Date.ComponentsFormatStyle(style: .wide, locale: locale, calendar: self, fields: Set(fields))
            .format(start..<end)
        #else
        let formatter = DateComponentsFormatter()
        formatter.calendar = self
        formatter.unitsStyle = .full
        formatter.allowedUnits = NSCalendar.Unit(components.map { component -> NSCalendar.Unit in
            switch component {
            case .year: .year
            case .month: .month
            case .weekOfMonth, .weekOfYear: .weekOfMonth
            case .day: .day
            case .hour: .hour
            case .minute: .minute
            default: .second
            }
        })
        return formatter.string(from: start, to: end) ?? ""
        #endif
    }
}
