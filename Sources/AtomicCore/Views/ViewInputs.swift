import AtomicGraph

/// Inputs passed to a view's graph construction (`SwiftUI._ViewInputs`, 377 base symbols [O, DISENO-FRONTERA §2,
/// DISENO-C3 §1-2]).
///
/// Pairs the common ``GraphInputs`` with the owning `Subgraph` (`owner`). The exact internal fields of Apple's
/// `_ViewInputs` (such as geometry projections via `CreateOffsetAttribute2`, FASE3 §5) are [?].
public struct ViewInputs {
    /// Common graph-level inputs (`time`, `environment`, `transaction`) [?, DISENO-C3 §2].
    @_spi(Host) public var base: GraphInputs

    /// The subgraph that owns the attributes created for this view [O, FASE4 §3, DISENO-C3 §2].
    @_spi(Host) public internal(set) var owner: Subgraph

    /// For each custom modifier whose body is being built, how to build the content it modifies.
    var modifierContent: [ObjectIdentifier: (ViewInputs) -> ViewOutputs] = [:]

    /// How the enclosing container places the views that a tuple or a `ForEach` produces, or `nil` to leave them on
    /// top of one another. Views in between, such as groups and composite views, pass it on.
    var arrangement: StackArrangement?

    /// These inputs for the content of a container that arranges it as `arrangement`.
    func arranged(_ arrangement: StackArrangement?) -> ViewInputs {
        var inputs = self
        inputs.arrangement = arrangement
        return inputs
    }

    /// These inputs for a view owned by `subgraph`.
    func owned(by subgraph: Subgraph) -> ViewInputs {
        var inputs = self
        inputs.owner = subgraph
        return inputs
    }

    /// Creates view inputs from `base` and `owner`.
    @_spi(Host) public init(base: GraphInputs, owner: Subgraph) {
        self.base = base
        self.owner = owner
    }
}
