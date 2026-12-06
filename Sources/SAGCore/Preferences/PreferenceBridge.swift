import SwiftAttributeGraph

/// A combiner whose children are added and removed by mutating its rule body, followed by an explicit invalidation
/// callback. It adds no dependency edges [O, FASE6 §4: `PreferenceBridge.addValue` / `removeValue`].
@_spi(Host) public final class PreferenceBridge<Key: PreferenceKey> {
    private let graph: Graph
    private let onInvalidate: () -> Void

    /// The attribute holding the combined value.
    @_spi(Host) public let combiner: Attribute<Key.Value>

    /// Creates a bridge with no children. `onInvalidate` runs after each added or removed child [O, FASE6 §4
    /// `graphInvalidation(from:)`].
    @_spi(Host) public init(graph: Graph, onInvalidate: @escaping () -> Void) {
        self.graph = graph
        self.onInvalidate = onInvalidate
        let makeCombiner = { Attribute(PreferenceCombiner<Key>(attributes: [])) }
        self.combiner = Subgraph.current != nil ? makeCombiner() : graph.rootSubgraph.apply(makeCombiner)
    }

    /// The combined value, bringing it up to date first if needed.
    @_spi(Host) public var value: Key.Value {
        combiner.value
    }

    /// Adds `child` to the children and invalidates the combiner [O, FASE6 §4 `addValue`].
    @_spi(Host) public func addChild(_ child: Attribute<Key.Value>) {
        combiner.mutateBody(as: PreferenceCombiner<Key>.self, invalidating: true) { body in
            body.attributes.append(WeakAttribute(child))
        }
        onInvalidate()
    }

    /// Removes `child` from the children and invalidates the combiner [O, FASE6 §4 `removeValue`].
    @_spi(Host) public func removeChild(_ child: Attribute<Key.Value>) {
        combiner.mutateBody(as: PreferenceCombiner<Key>.self, invalidating: true) { body in
            body.attributes.removeAll { $0.id == child.id }
        }
        onInvalidate()
    }
}
