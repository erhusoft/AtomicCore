import SwiftAttributeGraph

/// The rule that folds the live children of a preference key in array order [O, FASE6 §2-3].
///
/// A child whose weak reference no longer resolves is skipped. The first live child sets the accumulator and each later
/// one is folded in with ``PreferenceKey/reduce(value:nextValue:)``. With no live child the result is
/// ``PreferenceKey/defaultValue``.
@_spi(Host) public struct PreferenceCombiner<Key: PreferenceKey>: Rule {
    /// The children to combine, held weakly so the combiner never keeps a child's subgraph alive [O, FASE6 §2].
    @_spi(Host) public var attributes: [WeakAttribute<Key.Value>]

    /// Creates a combiner over `attributes`, in order.
    @_spi(Host) public init(attributes: [WeakAttribute<Key.Value>]) {
        self.attributes = attributes
    }

    /// The combined value.
    @_spi(Host) public var value: Key.Value {
        var accumulated: Key.Value?
        for child in attributes {
            guard let next = child.value else { continue }
            if var current = accumulated {
                Key.reduce(value: &current, nextValue: { next })
                accumulated = current
            } else {
                accumulated = next
            }
        }
        return accumulated ?? Key.defaultValue
    }
}
