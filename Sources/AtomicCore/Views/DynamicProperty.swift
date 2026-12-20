import Foundation
import AtomicGraph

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
    /// Gives this copy of the property storage of its own. A view value may be put in the hierarchy again, after the
    /// attributes of the place it was in are gone; what a place creates is its own and `_updateProperty` hands it to
    /// the value before each body.
    mutating func _detachStorage()
    mutating func _makeProperty(in subgraph: Subgraph, host: GraphHost)
    mutating func _updateProperty(from cached: Any)
}

/// Internal protocol for `DynamicProperty` boxes that also bind an environment attribute.
protocol _EnvironmentPropertyBox: _DynamicPropertyBox {
    mutating func _makeEnvironmentProperty(environment: Attribute<EnvironmentValues>?)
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
    private nonisolated(unsafe) static var discoveryCountsByType: [ObjectIdentifier: Int] = [:]

    package struct Instance {
        private let hasFields: Bool
        private let cachedBoxes: [Any]

        fileprivate init(hasFields: Bool, cachedBoxes: [Any] = []) {
            self.hasFields = hasFields
            self.cachedBoxes = cachedBoxes
        }

        package func update<Value>(_ value: inout Value) {
            guard hasFields else { return }
            if !cachedBoxes.isEmpty {
                var boxIndex = 0
                var stack: [Any] = [value]
                var isRoot = true
                while let current = stack.popLast() {
                    if var box = current as? _DynamicPropertyBox {
                        if boxIndex < cachedBoxes.count {
                            box._updateProperty(from: cachedBoxes[boxIndex])
                        }
                        boxIndex += 1
                        continue
                    }
                    for child in DynamicPropertyCache.stored(in: current, isRoot: isRoot).reversed() {
                        stack.append(child.value)
                    }
                    isRoot = false
                }
            }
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

    package static func discoveryCountForTesting<Value>(of _: Value.Type) -> Int {
        lock.lock()
        defer { lock.unlock() }
        return discoveryCountsByType[ObjectIdentifier(Value.self), default: 0]
    }

    package static func resetForTesting() {
        lock.lock()
        defer { lock.unlock() }
        cache.removeAll()
        discoveryCount = 0
        discoveryCountsByType.removeAll()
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
        discoveryCountsByType[key, default: 0] += 1
        return discovered
    }

    /// Discovers `DynamicProperty` fields iteratively and initializes any `_DynamicPropertyBox` instances.
    @_spi(Host) public static func make<Value>(
        for value: Value,
        subgraph: Subgraph,
        host: GraphHost,
        environment: Attribute<EnvironmentValues>? = nil
    ) -> Instance {
        let discovered = fields(for: value)
        var boxes: [Any] = []
        var stack: [Any] = [value]
        var isRoot = true
        while let current = stack.popLast() {
            if var envBox = current as? _EnvironmentPropertyBox {
                envBox._detachStorage()
                envBox._makeEnvironmentProperty(environment: environment ?? host.data.environment)
                envBox._makeProperty(in: subgraph, host: host)
                boxes.append(envBox)
                continue
            }
            if var box = current as? _DynamicPropertyBox {
                box._detachStorage()
                box._makeProperty(in: subgraph, host: host)
                boxes.append(box)
                continue
            }
            for child in stored(in: current, isRoot: isRoot).reversed() {
                stack.append(child.value)
            }
            isRoot = false
        }
        return Instance(hasFields: !discovered.isEmpty, cachedBoxes: boxes)
    }

    /// The stored properties of `value` that may hold its dynamic properties. A view or modifier kept by the one
    /// being installed is not looked into: its properties belong to the place where it is put, which may have another
    /// environment.
    ///
    /// Objects are not looked into either: a dynamic property is a stored value, never part of an object, and objects
    /// may point at each other, so walking into them could go on for ever.
    fileprivate static func stored(in value: Any, isRoot: Bool) -> [Mirror.Child] {
        guard isRoot || !(value is any View || value is any ViewModifier) else { return [] }
        let mirror = Mirror(reflecting: value)
        if !isRoot {
            switch mirror.displayStyle {
            case .class, .collection, .dictionary, .set:
                return []
            default:
                break
            }
        }
        return Array(mirror.children)
    }

    private static func discoverFields(in root: Any) -> [PropertyField] {
        var fields: [PropertyField] = []
        var stack: [(label: String?, value: Any, path: [Int])] = [(nil, root, [])]

        while let current = stack.popLast() {
            if current.value is _DynamicPropertyBox {
                fields.append(PropertyField(label: current.label, offsetPath: current.path))
                continue
            }
            let children = stored(in: current.value, isRoot: current.path.isEmpty)
            for index in stride(from: children.count - 1, through: 0, by: -1) {
                let child = children[index]
                stack.append((child.label, child.value, current.path + [index]))
            }
        }

        return fields
    }
}
