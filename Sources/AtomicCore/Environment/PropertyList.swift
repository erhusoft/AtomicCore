/// An immutable linked list of environment key-value entries (`SwiftUI.PropertyList`, 44 symbols
/// [O, FASE5 §1 #14-17]).
///
/// All lookups and content comparisons walk the linked list iteratively without recursion (AGENTS.md §2.1).
@_spi(Host) public struct PropertyList: Equatable {
    fileprivate class Element {
        let keyID: ObjectIdentifier
        let next: Element?

        init(keyID: ObjectIdentifier, next: Element?) {
            self.keyID = keyID
            self.next = next
        }

        /// Whether an element of the same key has an equal value.
        func hasValue(of other: Element) -> Bool { fatalError("an element without a value") }

        var description: String { fatalError("an element without a value") }
    }

    private final class Entry<K: EnvironmentKey>: Element {
        let value: K.Value

        init(value: K.Value, next: Element?) {
            self.value = value
            super.init(keyID: ObjectIdentifier(K.self), next: next)
        }

        override func hasValue(of other: Element) -> Bool {
            K._valuesEqual(value, unsafeDowncast(other, to: Entry<K>.self).value)
        }

        override var description: String { "EnvironmentPropertyKey<\(K.self)> = \(value)" }
    }

    fileprivate var head: Element?

    /// Creates an empty property list.
    public init() {
        self.head = nil
    }

    /// Whether the property list contains no entries.
    public var isEmpty: Bool {
        head == nil
    }

    /// Accesses the value for `key`, returning `K.defaultValue` when absent and prepending a new immutable node on set.
    public subscript<K: EnvironmentKey>(key: K.Type) -> K.Value {
        get {
            let target = ObjectIdentifier(key)
            var cursor = head
            while let node = cursor {
                if node.keyID == target { return unsafeDowncast(node, to: Entry<K>.self).value }
                cursor = node.next
            }
            return K.defaultValue
        }
        set {
            head = Entry<K>(value: newValue, next: head)
        }
    }

    /// Returns whether `self` and `other` share the exact same root element reference ($O(1)$ fast path).
    @_spi(Host) public func isIdentical(to other: PropertyList) -> Bool {
        head === other.head
    }

    /// Compares `self` and `other` by effective key-value content using an iterative dictionary pass ($O(N + M)$).
    @_spi(Host) public func contentEquals(_ other: PropertyList) -> Bool {
        // Most lists that are compared were made in the same way: the same keys, up to a list they share.
        var (first, second) = (head, other.head)
        while let lhs = first, let rhs = second, lhs !== rhs, lhs.keyID == rhs.keyID, lhs.hasValue(of: rhs) {
            (first, second) = (lhs.next, rhs.next)
        }
        if first === second { return true }
        if let lhs = first, let rhs = second, lhs.keyID == rhs.keyID {
            // The values of this key differ, unless both lists set it again before.
            var before = head
            while let node = before, node !== lhs, node.keyID != lhs.keyID { before = node.next }
            if before === lhs { return false }
        }

        let lhsMap = effectiveEntries()
        let rhsMap = other.effectiveEntries()
        guard lhsMap.count == rhsMap.count else { return false }

        for (keyID, lhsEntry) in lhsMap {
            guard let rhsEntry = rhsMap[keyID] else { return false }
            if lhsEntry !== rhsEntry, !lhsEntry.hasValue(of: rhsEntry) {
                return false
            }
        }
        return true
    }

    private func effectiveEntries() -> [ObjectIdentifier: Element] {
        var result: [ObjectIdentifier: Element] = [:]
        var cursor = head
        while let node = cursor {
            if result[node.keyID] == nil {
                result[node.keyID] = node
            }
            cursor = node.next
        }
        return result
    }

    public static func == (lhs: PropertyList, rhs: PropertyList) -> Bool {
        lhs.contentEquals(rhs)
    }
}

extension PropertyList: CustomStringConvertible {
    /// What was set, the last one first.
    public var description: String {
        var parts: [String] = []
        var cursor = head
        while let node = cursor {
            parts.append(node.description)
            cursor = node.next
        }
        return "[\(parts.joined(separator: ", "))]"
    }
}
