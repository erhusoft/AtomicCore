import Foundation
import Testing
import AtomicFoundationAdditions

/// Key-value observing and reading what a formatter writes, as Foundation does them: on macOS this checks Apple's, on
/// Windows ours.
@Suite struct ObservingAndFormattersTests {
    private final class Seen: @unchecked Sendable {
        private let lock = NSLock()
        private var values: [Double] = []
        func add(_ value: Double) { lock.lock(); values.append(value); lock.unlock() }
        var all: [Double] { lock.lock(); defer { lock.unlock() }; return values }
    }

    @MainActor @Test func aProgressTellsItsObserverWhenItMoves() async throws {
        let progress = Progress(totalUnitCount: 10)
        let seen = Seen()
        let observation = progress.observe(\.fractionCompleted, options: [.new]) { _, change in
            if let value = change.newValue { seen.add(value) }
        }
        progress.completedUnitCount = 5
        for _ in 0..<100 where seen.all.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        #expect(seen.all == [0.5])
        observation.invalidate()
        progress.completedUnitCount = 8
        try await Task.sleep(for: .milliseconds(100))
        #expect(seen.all == [0.5])
    }

    @Test func aFormatterReadsBackWhatItWrites() {
        let number = NumberFormatter()
        number.locale = Locale(identifier: "en_US")
        number.numberStyle = .decimal
        var object: AnyObject?
        #expect(number.getObjectValue(&object, for: "1,234", errorDescription: nil))
        #expect((object as? NSNumber)?.intValue == 1234)

        let date = DateFormatter()
        date.locale = Locale(identifier: "en_US_POSIX")
        date.timeZone = TimeZone(identifier: "UTC")
        date.dateFormat = "yyyy-MM-dd"
        object = nil
        #expect(date.getObjectValue(&object, for: "1970-01-02", errorDescription: nil))
        #expect((object as? Date)?.timeIntervalSince1970 == 86400)

        object = nil
        #expect(!number.getObjectValue(&object, for: "no es número", errorDescription: nil))
        #expect(object == nil)
    }
}
