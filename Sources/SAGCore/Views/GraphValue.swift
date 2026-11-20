import SwiftAttributeGraph

/// A typed wrapper around a view's attribute in the attribute graph (`SwiftUI._GraphValue<V>`, `0x1e7426bb0`
/// [O, FASE1_INVENTARIO §Grafo de vistas #13, DISENO-C3 §1-2]).
public struct GraphValue<V> {
    /// The underlying attribute holding `V` [O, FASE1_INVENTARIO #13].
    @_spi(Host) public let value: Attribute<V>

    /// Creates a graph value wrapping `value` (`SwiftUI._GraphValue.init(AttributeGraph.Attribute<A>)` [O]).
    @_spi(Host) public init(value: Attribute<V>) {
        self.value = value
    }
}
