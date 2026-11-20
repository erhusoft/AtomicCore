import Foundation
import SwiftAttributeGraph

/// A type that can read and update dynamic graph-backed properties.
public protocol DynamicProperty {
    /// Updates the property's stored values before its body is evaluated.
    mutating func update()
}

extension DynamicProperty {
    /// Default implementation that performs no work.
    public mutating func update() {}
}

/// Internal protocol used to connect `DynamicProperty` fields to a `GraphHost` and `Subgraph`.
protocol _DynamicPropertyBox {
    mutating func _makeProperty(in subgraph: Subgraph, host: GraphHost)
    mutating func _updateProperty(from cached: Any)
}

/// Metadata for a discovered `DynamicProperty` field on a type.
package struct PropertyField {
    package let label: String?
    package let offsetPath: [Int]
}

/// Discovers and caches `DynamicProperty` fields once per type using iterative `Mirror` traversal.
package enum DynamicPropertyCache {
    private static let lock = NSLock()
    private nonisolated(unsafe) static var cache: [ObjectIdentifier: [PropertyField]] = [:]
    private nonisolated(unsafe) static var discoveryCount: Int = 0

    package struct Instance {
        private let hasFields: Bool

        fileprivate init(hasFields: Bool) {
            self.hasFields = hasFields
        }

        package func update<Value>(_ value: inout Value) {
            guard hasFields else { return }
            if var prop = value as? DynamicProperty {
                prop.update()
                if let updated = prop as? Value {
                    value = updated
                }
            }
        }
    }

    package static var discoveryCountForTesting: Int {
        lock.lock()
        defer { lock.unlock() }
        return discoveryCount
    }

    package static func resetForTesting() {
        lock.lock()
        defer { lock.unlock() }
        cache.removeAll()
        discoveryCount = 0
    }

    /// Returns cached `DynamicProperty` fields for `Value`, discovering them once via iterative `Mirror`.
    package static func fields<Value>(for value: Value) -> [PropertyField] {
        let key = ObjectIdentifier(Value.self)
        lock.lock()
        if let cached = cache[key] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let discovered = discoverFields(in: value)

        lock.lock()
        defer { lock.unlock() }
        if let existing = cache[key] {
            return existing
        }
        cache[key] = discovered
        discoveryCount += 1
        return discovered
    }

    /// Discovers `DynamicProperty` fields iteratively and initializes any `_DynamicPropertyBox` instances.
    @_spi(Host) public static func make<Value>(
        for value: Value,
        subgraph: Subgraph,
        host: GraphHost
    ) -> Instance {
        let discovered = fields(for: value)
        var stack: [Any] = [value]
        while let current = stack.popLast() {
            if var box = current as? _DynamicPropertyBox {
                box._makeProperty(in: subgraph, host: host)
                continue
            }
            let mirror = Mirror(reflecting: current)
            for child in mirror.children.reversed() {
                stack.append(child.value)
            }
        }
        return Instance(hasFields: !discovered.isEmpty)
    }

    private static func discoverFields(in root: Any) -> [PropertyField] {
        var fields: [PropertyField] = []
        var stack: [(label: String?, value: Any, path: [Int])] = [(nil, root, [])]

        while let current = stack.popLast() {
            if current.value is _DynamicPropertyBox {
                fields.append(PropertyField(label: current.label, offsetPath: current.path))
                continue
            }
            let mirror = Mirror(reflecting: current.value)
            let children = Array(mirror.children)
            for index in stride(from: children.count - 1, through: 0, by: -1) {
                let child = children[index]
                stack.append((child.label, child.value, current.path + [index]))
            }
        }

        return fields
    }
}
