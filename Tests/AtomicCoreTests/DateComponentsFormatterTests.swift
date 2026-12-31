import Foundation
import Testing
import AtomicFoundationAdditions

/// The same texts as Foundation's `DateComponentsFormatter`: on macOS this checks Apple's, on Windows ours.
@Suite struct DateComponentsFormatterTests {
    private func text(_ seconds: TimeInterval, _ id: String, _ style: DateComponentsFormatter.UnitsStyle,
                      max: Int = 0) -> String? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: id)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let formatter = DateComponentsFormatter()
        formatter.calendar = calendar
        formatter.unitsStyle = style
        formatter.maximumUnitCount = max
        formatter.allowedUnits = [.year, .month, .weekOfMonth, .day, .hour, .minute, .second]
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        return formatter.string(from: start, to: start.addingTimeInterval(seconds))
    }

    @Test(arguments: [
        ("en_US", ["0 sec", "45 sec", "1 hr, 2 min", "2 hr, 16 min", "1 day, 1 hr", "3 days, 5 sec", "1 wk, 3 days"]),
        ("es_MX", ["0 s", "45 s", "1 h y 2 min", "2 h y 16 min", "1 día y 1 h", "3 días y 5 s", "1 sem. y 3 días"]),
        ("es_ES", ["0 s", "45 s", "1 h y 2 min", "2 h y 16 min", "1 d y 1 h", "3 d y 5 s", "1 sem. y 3 d"]),
        // French puts narrow and plain no-break spaces between the number and the unit, as the system writes them.
        ("fr_FR", ["0\u{202F}s", "45\u{202F}s", "1\u{202F}h et 2\u{A0}min", "2\u{202F}h et 16\u{A0}min",
                   "1\u{202F}j et 1\u{202F}h", "3\u{202F}j et 5\u{202F}s", "1\u{202F}sem. et 3\u{202F}j"]),
    ])
    func shortWithTwoUnits(id: String, expected: [String]) {
        #expect(Self.amounts.map { text($0, id, .short, max: 2) } == expected)
    }

    @Test(arguments: [
        ("en_US", ["0 seconds", "45 seconds", "1 hour, 2 minutes", "2 hours, 16 minutes", "1 day, 1 hour",
                   "3 days, 5 seconds", "1 week, 3 days"]),
        ("es_MX", ["0 segundos", "45 segundos", "1 hora y 2 minutos", "2 horas y 16 minutos", "1 día y 1 hora",
                   "3 días y 5 segundos", "1 semana y 3 días"]),
        ("fr_FR", ["0\u{A0}seconde", "45\u{A0}secondes", "1\u{A0}heure et 2 minutes", "2\u{A0}heures et 16 minutes",
                   "1\u{A0}jour et 1\u{A0}heure", "3\u{A0}jours et 5\u{A0}secondes", "1\u{A0}semaine et 3\u{A0}jours"]),
    ])
    func fullWithTwoUnits(id: String, expected: [String]) {
        #expect(Self.amounts.map { text($0, id, .full, max: 2) } == expected)
    }

    @Test func fullWithOneUnitAndTheOtherStyles() {
        #expect(Self.amounts.map { text($0, "en_US", .full, max: 1) } ==
                ["0 seconds", "45 seconds", "1 hour", "2 hours", "1 day", "3 days", "1 week"])
        #expect(Self.amounts.map { text($0, "en_US", .abbreviated, max: 2) } ==
                ["0s", "45s", "1h 2m", "2h 16m", "1d 1h", "3d 5s", "1w 3d"])
        #expect(Self.amounts.map { text($0, "es_ES", .abbreviated, max: 2) } ==
                ["0 s", "45 s", "1 h 2 min", "2 h 16 min", "1 d 1 h", "3 d 5 s", "1 sem 3 d"])
        #expect(Self.amounts.map { text($0, "en_US", .positional) } ==
                ["0", "45", "1:02:00", "2:15:30", "1d 1:00:00", "3d 0:00:05", "1w 3d 0:00:00"])
    }

    @Test func monthsAndYearsCountFromTheStart() {
        #expect(text(40 * 86400, "en_US", .full, max: 2) == "1 month, 1 week")
        #expect(text(400 * 86400, "es_MX", .full, max: 2) == "1 año y 1 mes")
        #expect(text(-3720, "en_US", .short, max: 2) == "-1 hr, 2 min")
    }

    private static let amounts: [TimeInterval] = [0, 45, 3720, 8130, 90000, 3 * 86400 + 5, 10 * 86400]
}
