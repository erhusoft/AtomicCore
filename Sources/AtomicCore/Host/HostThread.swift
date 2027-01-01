import AtomicFoundationAdditions
import Foundation

/// Whether a place is used from the main thread only, and what to do when something comes from another one.
///
/// A graph is used from a single thread, but the program may change its state from any of them, as when what it asked for
/// in the background arrives. What is made in the main thread is used from it.
struct HostThread {
    let isMain: Bool

    static var current: HostThread { HostThread(isMain: Self.isMainThread) }

    /// Whether this is not the thread the place is used from.
    var isElsewhere: Bool { isMain && !Self.isMainThread }

    /// Runs `action` now, or as soon as the thread of the place can when this is another one.
    func run(_ action: @escaping () -> Void) {
        guard isElsewhere else { return action() }
        nonisolated(unsafe) let action = action
        DispatchQueue.main.async { action() }
    }

    /// The main thread, or the main queue wherever it runs. On Windows the main queue and the main actor may run in
    /// another thread, as in the tests; what comes from there is not from elsewhere, since `run` sends work to it.
    private static var isMainThread: Bool {
        MainThread.isCurrent || DispatchQueue.getSpecific(key: mainQueueKey) == true
    }

    /// Marks the main queue, so that its work is known wherever it runs.
    private static let mainQueueKey: DispatchSpecificKey<Bool> = {
        let key = DispatchSpecificKey<Bool>()
        DispatchQueue.main.setSpecific(key: key, value: true)
        return key
    }()

    /// Guards what several threads may look at. It is only held while something is copied.
    static func locked<Result>(_ body: () -> Result) -> Result {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    private static let lock = NSLock()
}
