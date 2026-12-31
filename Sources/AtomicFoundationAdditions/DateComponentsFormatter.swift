// A formatter that writes amounts of time, such as "2 hours, 15 minutes": the Foundation of Windows declares it
// unavailable. This one writes the units and joins them with the data of ICU, the same that Foundation uses on the Mac.
#if !canImport(Darwin)
import Foundation
import _FoundationICU

/// Writes amounts of time, as `"1 hour, 2 minutes"` or `"1:02:00"` (`Foundation.DateComponentsFormatter`).
///
/// `includesApproximationPhrase` and `includesTimeRemainingPhrase` are kept but write nothing more, and `brief` writes
/// what `short` does but with the units joined as `abbreviated` joins them.
open class DateComponentsFormatter: Formatter {
    /// How the units are written (`Foundation.DateComponentsFormatter.UnitsStyle`).
    public enum UnitsStyle: Int, Sendable {
        /// `"1:02:00"`.
        case positional = 0
        /// `"1h 2m"`.
        case abbreviated = 1
        /// `"1 hr, 2 min"`.
        case short = 2
        /// `"1 hour, 2 minutes"`.
        case full = 3
        /// `"one hour, two minutes"`.
        case spellOut = 4
        /// `"1hr 2min"`.
        case brief = 5
    }

    /// Which units that are zero are written (`Foundation.DateComponentsFormatter.ZeroFormattingBehavior`).
    public struct ZeroFormattingBehavior: OptionSet, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }

        public static let none = ZeroFormattingBehavior([])
        public static let `default` = ZeroFormattingBehavior(rawValue: 1 << 0)
        public static let dropLeading = ZeroFormattingBehavior(rawValue: 1 << 1)
        public static let dropMiddle = ZeroFormattingBehavior(rawValue: 1 << 2)
        public static let dropTrailing = ZeroFormattingBehavior(rawValue: 1 << 3)
        public static let dropAll: ZeroFormattingBehavior = [.dropLeading, .dropMiddle, .dropTrailing]
        public static let pad = ZeroFormattingBehavior(rawValue: 1 << 16)
    }

    open var unitsStyle: UnitsStyle = .positional
    /// The units it may write; with none, from years to seconds.
    open var allowedUnits: NSCalendar.Unit = []
    open var zeroFormattingBehavior: ZeroFormattingBehavior = .default
    open var calendar: Calendar?
    /// Where an interval starts, so that months and years have a length; with none, the present.
    open var referenceDate: Date?
    open var allowsFractionalUnits = false
    /// How many units are written at most, the last one rounded; zero writes them all.
    open var maximumUnitCount = 0
    open var collapsesLargestUnit = false
    open var includesApproximationPhrase = false
    open var includesTimeRemainingPhrase = false

    public override init() { super.init() }
    public required init?(coder: NSCoder) { super.init(coder: coder) }

    open override func string(for obj: Any?) -> String? {
        switch obj {
        case let interval as TimeInterval: string(from: interval)
        case let number as NSNumber: string(from: number.doubleValue)
        case let components as DateComponents: string(from: components)
        default: nil
        }
    }

    open func string(from ti: TimeInterval) -> String? {
        guard ti.isFinite else { return nil }
        let start = referenceDate ?? Date()
        return string(from: start, to: start.addingTimeInterval(ti))
    }

    open func string(from components: DateComponents) -> String? {
        let calendar = resolvedCalendar
        let start = referenceDate ?? Date()
        guard let end = calendar.date(byAdding: components, to: start) else { return nil }
        return string(from: start, to: end)
    }

    open func string(from startDate: Date, to endDate: Date) -> String? {
        let calendar = resolvedCalendar
        let negative = endDate < startDate
        let (start, end) = negative ? (endDate, startDate) : (startDate, endDate)
        let units = Self.order.filter { (allowedUnits.isEmpty ? Self.defaultUnits : allowedUnits).contains($0.unit) }
        guard !units.isEmpty else { return nil }
        var amounts = values(units, from: start, to: end, in: calendar)
        // As on the Mac, the positional style writes every unit from the first that is not zero.
        let limit = unitsStyle == .positional ? 0 : maximumUnitCount
        if limit > 0, let shown = shownIndices(amounts).prefix(limit).last {
            // The last unit written is rounded to the nearest, and what it carries is counted again.
            var kept = DateComponents()
            for index in 0...shown { kept.setValue(amounts[index], for: units[index].component) }
            if let base = calendar.date(byAdding: kept, to: start),
               let next = calendar.date(byAdding: units[shown].component, value: 1, to: base),
               end.timeIntervalSince(base) * 2 >= next.timeIntervalSince(base) {
                amounts = values(units, from: start, to: next, in: calendar)
            } else if let base = calendar.date(byAdding: kept, to: start) {
                amounts = values(units, from: start, to: base, in: calendar)
            }
        }
        var shown = shownIndices(amounts)
        if limit > 0 { shown = Array(shown.prefix(limit)) }
        let locale = calendar.locale ?? .current
        if unitsStyle == .positional {
            return positional(units, amounts, shown, negative: negative, locale: locale)
        }
        let parts = shown.enumerated().map { place, index in
            unit(units[index].icu, negative && place == 0 ? -amounts[index] : amounts[index], locale: locale)
        }
        return ICU.list(parts, locale: locale.identifier, width: listWidth)
    }

    /// The text of `components` in `unitsStyle` (`Foundation.DateComponentsFormatter.localizedString(from:unitsStyle:)`).
    open class func localizedString(from components: DateComponents, unitsStyle: UnitsStyle) -> String? {
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = unitsStyle
        return formatter.string(from: components)
    }

    // MARK: Units

    private struct Unit {
        let unit: NSCalendar.Unit
        let component: Calendar.Component
        let icu: String
        let narrow: Bool
    }

    private static let order: [Unit] = [
        Unit(unit: .year, component: .year, icu: "year", narrow: false),
        Unit(unit: .month, component: .month, icu: "month", narrow: false),
        Unit(unit: .weekOfMonth, component: .weekOfMonth, icu: "week", narrow: false),
        Unit(unit: .day, component: .day, icu: "day", narrow: false),
        Unit(unit: .hour, component: .hour, icu: "hour", narrow: true),
        Unit(unit: .minute, component: .minute, icu: "minute", narrow: true),
        Unit(unit: .second, component: .second, icu: "second", narrow: true),
    ]

    private static let defaultUnits: NSCalendar.Unit = [.year, .month, .weekOfMonth, .day, .hour, .minute, .second]

    private var resolvedCalendar: Calendar { calendar ?? .current }

    private func values(_ units: [Unit], from start: Date, to end: Date, in calendar: Calendar) -> [Int] {
        let components = calendar.dateComponents(Set(units.map(\.component)), from: start, to: end)
        return units.map { components.value(for: $0.component) ?? 0 }
    }

    /// The units written: those that are not zero, as `zeroFormattingBehavior` says, or the smallest when all are.
    private func shownIndices(_ amounts: [Int]) -> [Int] {
        guard let first = amounts.firstIndex(where: { $0 != 0 }) else { return [amounts.count - 1] }
        let last = amounts.lastIndex(where: { $0 != 0 }) ?? first
        var behavior = zeroFormattingBehavior
        if behavior.contains(.default) { behavior = unitsStyle == .positional ? .dropLeading : .dropAll }
        return amounts.indices.filter { index in
            if amounts[index] != 0 { return true }
            if index < first { return !behavior.contains(.dropLeading) }
            if index > last { return !behavior.contains(.dropTrailing) }
            return !behavior.contains(.dropMiddle)
        }
    }

    private var listWidth: UListFormatterWidth {
        switch unitsStyle {
        case .full, .spellOut: ULISTFMT_WIDTH_WIDE
        case .short: ULISTFMT_WIDTH_SHORT
        default: ULISTFMT_WIDTH_NARROW
        }
    }

    private func unit(_ name: String, _ value: Int, locale: Locale) -> String {
        let width = switch unitsStyle {
        case .full, .spellOut: "full-name"
        case .short, .brief: "short"
        default: "narrow"
        }
        let text = ICU.number("measure-unit/duration-\(name) unit-width-\(width)", Double(value), locale: locale.identifier)
        guard unitsStyle == .spellOut else { return text }
        // The number spelled out where the digits were, as Foundation does on the Mac.
        let digits = ICU.number("", Double(value), locale: locale.identifier)
        let spelled = NumberFormatter()
        spelled.locale = locale
        spelled.numberStyle = .spellOut
        guard let words = spelled.string(from: NSNumber(value: value)), let range = text.range(of: digits) else { return text }
        return text.replacingCharacters(in: range, with: words)
    }

    /// `"1:02:00"`: hours, minutes and seconds with colons, and the larger units before them as `abbreviated` writes them.
    private func positional(_ units: [Unit], _ amounts: [Int], _ shown: [Int], negative: Bool, locale: Locale) -> String {
        var large: [String] = []
        var clock: [String] = []
        let padded = zeroFormattingBehavior.contains(.pad)
        for index in shown {
            if units[index].narrow {
                let value = amounts[index]
                clock.append(clock.isEmpty && !padded ? String(value) : (value < 10 ? "0\(value)" : String(value)))
            } else {
                large.append(ICU.number("measure-unit/duration-\(units[index].icu) unit-width-narrow",
                                        Double(amounts[index]), locale: locale.identifier))
            }
        }
        let text = (large + (clock.isEmpty ? [] : [clock.joined(separator: ":")])).joined(separator: " ")
        return negative ? "-" + text : text
    }
}

/// The formatters of ICU that Foundation keeps under names of its own.
enum ICU {
    /// `value` as a number skeleton of ICU writes it in `locale`, such as `"2 hours"`.
    static func number(_ skeleton: String, _ value: Double, locale: String) -> String {
        var status = U_ZERO_ERROR
        let characters = Array(skeleton.utf16)
        guard let formatter = swift_unumf_openForSkeletonAndLocale(characters, Int32(characters.count), locale, &status),
              status.rawValue <= 0 else { return String(Int(value)) }
        defer { swift_unumf_close(formatter) }
        guard let result = swift_unumf_openResult(&status) else { return String(Int(value)) }
        defer { swift_unumf_closeResult(result) }
        swift_unumf_formatDouble(formatter, value, result, &status)
        var buffer = [UChar](repeating: 0, count: 256)
        let length = swift_unumf_resultToString(result, &buffer, Int32(buffer.count), &status)
        guard status.rawValue <= 0 else { return String(Int(value)) }
        return String(decoding: buffer[0..<Int(length)], as: UTF16.self)
    }

    /// `items` joined as a list of units is joined in `locale`, such as `"1 hour, 2 minutes"` or `"1 h y 2 min"`.
    static func list(_ items: [String], locale: String, width: UListFormatterWidth) -> String {
        guard items.count > 1 else { return items.first ?? "" }
        var status = U_ZERO_ERROR
        guard let formatter = swift_ulistfmt_openForType(locale, ULISTFMT_TYPE_UNITS, width, &status),
              status.rawValue <= 0 else { return items.joined(separator: ", ") }
        defer { swift_ulistfmt_close(formatter) }
        let strings = items.map { Array($0.utf16) }
        let pointers = strings.map { string -> UnsafeMutablePointer<UChar> in
            let pointer = UnsafeMutablePointer<UChar>.allocate(capacity: max(1, string.count))
            pointer.initialize(from: string, count: string.count)
            return pointer
        }
        defer { pointers.forEach { $0.deallocate() } }
        var lengths = strings.map { Int32($0.count) }
        var constants: [UnsafePointer<UChar>?] = pointers.map { UnsafePointer($0) }
        var buffer = [UChar](repeating: 0, count: 1024)
        let length = swift_ulistfmt_format(formatter, &constants, &lengths, Int32(items.count), &buffer,
                                           Int32(buffer.count), &status)
        guard status.rawValue <= 0 else { return items.joined(separator: ", ") }
        return String(decoding: buffer[0..<Int(length)], as: UTF16.self)
    }
}
#endif
