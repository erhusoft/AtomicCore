import Foundation

/// Update transaction bracket and action queue (`SwiftUI.Update` in Apple's SwiftUICore [O, DISENO §2, FASE2 §1.4, §3.1]).
///
/// In Apple's SwiftUICore, `Update.begin()` and `Update.end()` bracket host destruction (`GraphHost.invalidate()`,
/// `GraphHost.Data.invalidate()`, `ViewGraph.deinit`) and render passes (`ViewRendererHost.render`), while
/// `Update.enqueueAction` and `Update.dispatchActions` queue and drain deferred actions [O, FASE2 §1.4, §2.3, §3.1].
///
/// Each graph is used from a single thread, but separate graphs may run on separate threads and they all share this
/// static state. A recursive lock is therefore held from the outermost `begin()` to its `end()`, so updates of
/// different graphs take turns.
@_spi(Host) public enum Update {
    private struct Observer {
        let id: Int
        let onBegin: () -> Void
        let onEnd: () -> Void
    }

    private static let lock = NSRecursiveLock()
    nonisolated(unsafe) private static var depth: Int = 0
    nonisolated(unsafe) private static var actions: [() -> Void] = []
    nonisolated(unsafe) private static var observers: [Observer] = []
    nonisolated(unsafe) private static var nextObserverID: Int = 1

    /// Current nesting depth of `Update.begin()` / `Update.end()`.
    @_spi(Host) public static var currentDepth: Int { locked { depth } }

    private static func locked<Result>(_ body: () -> Result) -> Result {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    /// Enters an update scope (`SwiftUI.Update.begin()` [O, FASE2 §1.4, §3.1]).
    @_spi(Host) public static func begin() {
        // Released by the matching `end()`.
        lock.lock()
        depth += 1
        let snapshot = observers
        for observer in snapshot {
            observer.onBegin()
        }
    }

    /// Leaves an update scope and drains queued actions when the outermost scope closes (`SwiftUI.Update.end()`
    /// [O, FASE2 §1.4, §3.1]).
    @_spi(Host) public static func end() {
        precondition(depth > 0, "Update.end: unbalanced call")
        if depth == 1 {
            dispatchActions()
        }
        depth -= 1
        let snapshot = observers
        for observer in snapshot {
            observer.onEnd()
        }
        lock.unlock()
    }

    /// Enqueues an action to be executed by ``dispatchActions()`` (`SwiftUI.Update.enqueueAction` [O, FASE2 §1.4, §2.3]).
    @_spi(Host) public static func enqueueAction(_ action: @escaping () -> Void) {
        locked { actions.append(action) }
    }

    /// Drains all queued actions iteratively in FIFO order (`SwiftUI.Update.dispatchActions` [O, FASE2 §3.1]).
    @_spi(Host) public static func dispatchActions() {
        locked {
            while !actions.isEmpty {
                let batch = actions
                actions.removeAll(keepingCapacity: true)
                for action in batch {
                    action()
                }
            }
        }
    }

    /// Registers an observer for `Update.begin()` and `Update.end()` transitions (test and trace hook).
    @discardableResult
    package static func addObserver(
        onBegin: @escaping () -> Void = {},
        onEnd: @escaping () -> Void = {}
    ) -> Int {
        locked {
            let id = nextObserverID
            nextObserverID += 1
            observers.append(Observer(id: id, onBegin: onBegin, onEnd: onEnd))
            return id
        }
    }

    /// Removes an observer previously registered with ``addObserver(onBegin:onEnd:)``.
    package static func removeObserver(_ token: Int) {
        locked { observers.removeAll { $0.id == token } }
    }
}
