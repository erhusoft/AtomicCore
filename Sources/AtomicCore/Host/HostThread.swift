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

    private static var isMainThread: Bool {
        #if canImport(Darwin)
        pthread_main_np() != 0
        #else
        Thread.isMainThread
        #endif
    }

    /// Guards what several threads may look at. It is only held while something is copied.
    static func locked<Result>(_ body: () -> Result) -> Result {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    private static let lock = NSLock()
}
