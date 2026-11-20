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

/// Caches resolved `DynamicProperty` boxes for a value using iterative `Mirror` traversal.
public struct DynamicPropertyCache {
    private var entries: [(label: String?, value: Any)]

    private init(entries: [(label: String?, value: Any)]) {
        self.entries = entries
    }

    /// Builds a cache by iteratively walking `value` and initializing any `_DynamicPropertyBox` fields.
    @_spi(Host) public static func make<Value>(
        for value: Value,
        subgraph: Subgraph,
        host: GraphHost
    ) -> DynamicPropertyCache {
        var collected: [(label: String?, value: Any)] = []
        var stack: [(label: String?, value: Any)] = [(nil, value)]

        while let current = stack.popLast() {
            if var box = current.value as? _DynamicPropertyBox {
                box._makeProperty(in: subgraph, host: host)
                collected.append((current.label, box))
                continue
            }
            let mirror = Mirror(reflecting: current.value)
            for child in mirror.children.reversed() {
                stack.append((child.label, child.value))
            }
        }

        return DynamicPropertyCache(entries: collected)
    }

    /// Updates `value` with the cached `DynamicProperty` boxes.
    public func update<Value>(_ value: inout Value) {
        if entries.isEmpty { return }
        if var prop = value as? DynamicProperty {
            prop.update()
            if let updated = prop as? Value {
                value = updated
            }
        }
    }
}
