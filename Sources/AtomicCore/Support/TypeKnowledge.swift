import Foundation

/// What is known of each type of view, shared by every graph. Graphs may be made in several threads at once, so it is
/// read and written under a lock, held only while one entry is looked at.
final class TypeKnowledge<Key: Hashable>: @unchecked Sendable {
    private var known: [Key: Bool] = [:]
    private let lock = NSLock()

    subscript(key: Key) -> Bool? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return known[key]
        }
        set {
            lock.lock()
            defer { lock.unlock() }
            known[key] = newValue
        }
    }
}
