import SwiftAttributeGraph

/// A typed wrapper around a view's attribute in the attribute graph (`SwiftUI._GraphValue<V>`, `0x1e7426bb0`
/// [O, FASE1_INVENTARIO §Grafo de vistas #13, DISENO-C3 §1-2]).
public struct GraphValue<Value> {
    /// The underlying attribute holding `Value` [O, FASE1_INVENTARIO #13].
    @_spi(Host) public let value: Attribute<Value>

    /// Creates a graph value wrapping `value` (`SwiftUI._GraphValue.init(AttributeGraph.Attribute<A>)` [O]).
    @_spi(Host) public init(value: Attribute<Value>) {
        self.value = value
    }

    /// Accesses a property of the graph value via key path projection (`SwiftUI._GraphValue.subscript`).
    public subscript<U>(keyPath: KeyPath<Value, U>) -> GraphValue<U> {
        GraphValue<U>(value: value[keyPath: keyPath])
    }
}

extension GraphValue: Equatable {
    public static func == (a: GraphValue<Value>, b: GraphValue<Value>) -> Bool {
        a.value == b.value
    }
}

public typealias _GraphValue<Value> = GraphValue<Value>
public typealias _ViewInputs = ViewInputs
public typealias _ViewOutputs = ViewOutputs

/// Placeholder for SwiftUI._Graph.
public struct _Graph {
    public init() {}
}

/// Inputs for constructing view lists (`SwiftUI._ViewListInputs`).
public struct _ViewListInputs {
    public init() {}
}

/// Outputs produced by constructing view lists (`SwiftUI._ViewListOutputs`).
public struct _ViewListOutputs {
    public init() {}
}
