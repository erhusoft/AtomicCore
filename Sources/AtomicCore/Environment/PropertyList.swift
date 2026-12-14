/// An immutable linked list of environment key-value entries (`SwiftUI.PropertyList`, 44 symbols
/// [O, FASE5 §1 #14-17]).
///
/// All lookups and content comparisons walk the linked list iteratively without recursion (AGENTS.md §2.1).
@_spi(Host) public struct PropertyList: Equatable {
    private final class Element {
        let keyID: ObjectIdentifier
        let value: Any
        let equals: (Any, Any) -> Bool
        let next: Element?

        init(
            keyID: ObjectIdentifier,
            value: Any,
            equals: @escaping (Any, Any) -> Bool,
            next: Element?
        ) {
            self.keyID = keyID
            self.value = value
            self.equals = equals
            self.next = next
        }
    }

    private var head: Element?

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
                if node.keyID == target, let typed = node.value as? K.Value {
                    return typed
                }
                cursor = node.next
            }
            return K.defaultValue
        }
        set {
            let target = ObjectIdentifier(key)
            head = Element(
                keyID: target,
                value: newValue,
                equals: { lhs, rhs in
                    guard let l = lhs as? K.Value, let r = rhs as? K.Value else { return false }
                    return K._valuesEqual(l, r)
                },
                next: head
            )
        }
    }

    /// Returns whether `self` and `other` share the exact same root element reference ($O(1)$ fast path).
    @_spi(Host) public func isIdentical(to other: PropertyList) -> Bool {
        head === other.head
    }

    /// Compares `self` and `other` by effective key-value content using an iterative dictionary pass ($O(N + M)$).
    @_spi(Host) public func contentEquals(_ other: PropertyList) -> Bool {
        if isIdentical(to: other) { return true }

        let lhsMap = effectiveEntries()
        let rhsMap = other.effectiveEntries()
        guard lhsMap.count == rhsMap.count else { return false }

        for (keyID, lhsEntry) in lhsMap {
            guard let rhsEntry = rhsMap[keyID] else { return false }
            if !lhsEntry.equals(lhsEntry.value, rhsEntry.value) {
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
