import Foundation
import Testing
import AtomicFoundationAdditions

private final class Tracked {
    static let lock = NSLock()
    nonisolated(unsafe) static var alive = 0
    init() { Self.lock.withLock { Self.alive += 1 } }
    deinit { Self.lock.withLock { Self.alive -= 1 } }
}

private let numbers = ThreadLocal<Int>()
private let objects = ThreadLocal<Tracked>()

/// Each thread keeps its own value, at the cost of the storage of the system, and lets it go when it ends.
@Suite("ThreadLocalTests", .serialized)
struct ThreadLocalTests {
    @Test func eachThreadHasItsOwnValue() {
        numbers.value = 1
        let done = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var seen: [Int?] = []
        Thread {
            seen.append(numbers.value)
            numbers.value = 2
            seen.append(numbers.value)
            done.signal()
        }.start()
        done.wait()
        #expect(seen == [nil, 2])
        #expect(numbers.value == 1)
        numbers.value = 3
        #expect(numbers.value == 3)
        numbers.value = nil
        #expect(numbers.value == nil)
    }

    @Test func aValueIsLetGoOfWhenReplacedAndWhenItsThreadEnds() {
        let before = Tracked.alive
        objects.value = Tracked()
        objects.value = Tracked()
        #expect(Tracked.alive == before + 1)
        objects.value = nil
        #expect(Tracked.alive == before)
        let done = DispatchSemaphore(value: 0)
        Thread {
            objects.value = Tracked()
            done.signal()
        }.start()
        done.wait()
        // The thread ends after it signals.
        for _ in 0..<200 where Tracked.alive != before { Thread.sleep(forTimeInterval: 0.005) }
        #expect(Tracked.alive == before)
    }

    @Test func theMainThreadIsKnown() {
        #expect(MainThread.isCurrent == Thread.isMainThread)
        // Asked twice, as the second answer is the one that was kept.
        #expect(MainThread.isCurrent == Thread.isMainThread)
        let done = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var elsewhere: [Bool] = []
        Thread {
            elsewhere = [MainThread.isCurrent, MainThread.isCurrent]
            done.signal()
        }.start()
        done.wait()
        #expect(elsewhere == [false, false])
    }
}
