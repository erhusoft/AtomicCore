import Foundation
import Testing
@_spi(Host) @testable import AtomicCore

private final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    func increment() {
        lock.lock()
        count += 1
        lock.unlock()
    }

    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }
}

/// Separate hosts may render on separate threads, and they all share the action queue.
@Suite @MainActor
 struct UpdateThreadingTests {
    @Test func everyActionRunsOnceWhenThreadsUpdateAtTheSameTime() {
        let counter = Counter()
        DispatchQueue.concurrentPerform(iterations: 8) { _ in
            for _ in 0..<2_000 {
                Update.begin()
                Update.enqueueAction { counter.increment() }
                Update.end()
            }
        }
        #expect(counter.value == 16_000)
    }
}
