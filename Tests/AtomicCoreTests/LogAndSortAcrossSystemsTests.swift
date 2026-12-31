import Foundation
import Testing
@testable import AtomicOSLog
import AtomicFoundationAdditions

#if canImport(ObjectiveC)
@objc(AtomicSortRow) private final class SortRow: NSObject, Identifiable {
    @objc var flag: Bool
    let id: Int
    init(_ id: Int, _ flag: Bool) { self.id = id; self.flag = flag }
}
#else
private final class SortRow: NSObject, Identifiable {
    var flag: Bool
    var maybe: Bool?
    let id: Int
    init(_ id: Int, _ flag: Bool, _ maybe: Bool? = nil) { self.id = id; self.flag = flag; self.maybe = maybe }
}
#endif

/// The `Logger` of OSLog and sorting objects by a truth value, with the same names on both systems.
@Suite(.serialized)
struct LogAndSortAcrossSystemsTests {
    @Test func aLoggerTakesTheMessagesOfOSLog() {
        let logger = Logger(subsystem: "com.example.atomic", category: "Tests")
        let name = "body", count = 3, ratio = 0.5, flag = true, bits: UInt = 26
        logger.info("\(name, privacy: .public) changed \(count) times")
        logger.debug("\(ratio, format: .fixed(precision: 2)) \(flag) \(Int.self)")
        logger.log(level: .error, "\(bits, format: .hex, align: .right(columns: 4))")
        Logger().notice("plain")
    }

    #if !canImport(OSLog)
    /// On Windows the messages go to the console, written with their values as the console of Xcode shows them.
    @Test func onWindowsTheMessagesAreWrittenWithTheirValues() {
        var written: [(String, OSLogType)] = []
        let previous = Logger.write
        Logger.write = { written.append(($0, $1)) }
        defer { Logger.write = previous }
        let logger = Logger(subsystem: "com.example.atomic", category: "Tests")
        let name = "body", count = 26, ratio = 0.5, bits: UInt = 26
        logger.info("\(name, privacy: .public) changed \(count) times")
        logger.debug("\(ratio, format: .fixed(precision: 2)) \(true) \(true, format: .answer)")
        logger.error("[\(bits, format: .hex, align: .right(columns: 4))] [\(name, align: .left(columns: 6))]")
        logger.fault("\(Int.self, privacy: .public)")
        logger.notice("\(ratio) \(Float(1.25)) \(bits, format: .hex(includePrefix: true)) \(name)")
        logger.notice("""
            \(-5, format: .decimal(explicitPositiveSign: true, minDigits: 3)) \(7, format: .decimal(explicitPositiveSign: true)) \
            \(1234.5, format: .exponential) \(UInt(255), format: .octal(includePrefix: true)) \
            \(UInt(255), format: .hex(includePrefix: true, uppercase: true, minDigits: 4))
            """)
        // What the Mac keeps in its log for the same messages, read with `OSLogStore`, but the values it hides
        // where no debugger is attached (`<private>`) and those of debug, which it does not keep.
        #expect(written.map(\.0) == ["body changed 26 times", "0.50 true YES", "[  1a] [body  ]", "Int",
                                     "0.500000 1.250000 0x1a body", "-005 +7 1.234500e+03 0o377 0x00FF"])
        #expect(written.map(\.1) == [.info, .debug, .error, .fault, .default, .default])
    }
    #endif

    /// As the Mac sorts objects of Objective-C by a truth value: false before true, keeping the order of equals.
    @Test func objectsAreSortedByATruthValue() {
        let rows = [SortRow(0, true), SortRow(1, false), SortRow(2, true), SortRow(3, false)]
        #expect(rows.sorted(using: SortDescriptor(\SortRow.flag)).map(\.id) == [1, 3, 0, 2])
        #expect(rows.sorted(using: SortDescriptor(\SortRow.flag, order: .reverse)).map(\.id) == [0, 2, 1, 3])
    }

    #if !canImport(ObjectiveC)
    @Test func onWindowsNothingGoesBeforeFalse() {
        let rows = [SortRow(0, true, true), SortRow(1, true, nil), SortRow(2, true, false)]
        #expect(rows.sorted(using: SortDescriptor(\SortRow.maybe)).map(\.id) == [1, 2, 0])
    }
    #endif
}
