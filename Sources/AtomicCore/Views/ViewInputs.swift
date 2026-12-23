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

    /// The modifiers around that say how the changes inside are animated.
    var animations: AnimationSurroundings?

    /// Who draws the texts inside, when it is not the system.
    var textRenderer: TextRendererSource?
    /// Whether a view around asks for the layouts of the texts inside.
    var wantsTextLayouts = false

    /// How the enclosing container places the views that a tuple or a `ForEach` produces, or `nil` to leave them on
    /// top of one another. Views in between, such as groups and composite views, pass it on.
    var arrangement: StackArrangement?

    /// What the row of a lazy stack that this is in would lose if it were made again.
    var rowMemory: RowMemory?
    /// Whether there is a scroll view around, which says which rows of a lazy stack are needed.
    var isInScrollView = false
    /// The size of what the container around shows, or `nil` when it is the window.
    var containerExtent: ContainerExtent?
    /// Whether a `ForEach` arranged by the enclosing container makes only the rows that are needed.
    private(set) var isLazy = false
    /// Whether the next container is one with the lazy one around it, as a section of a lazy stack is.
    private var passesLaziness = false

    /// These inputs for the content of a container that arranges it as `arrangement`.
    func arranged(_ arrangement: StackArrangement?) -> ViewInputs {
        var inputs = self
        inputs.arrangement = arrangement
        inputs.isLazy = isLazy && passesLaziness
        inputs.passesLaziness = false
        return inputs
    }

    /// The outputs of a stack made with these inputs. In a lazy one it is a single row, that appears whole.
    func asOneRow(_ outputs: ViewOutputs) -> ViewOutputs {
        guard isLazy, !passesLaziness else { return outputs }
        var outputs = outputs
        wrapNode(&outputs, owner: owner) { child in child.redrawing { child.items(in: $0) } }
        return outputs
    }

    /// These inputs for the content of a lazy container.
    func arrangedLazily(_ arrangement: StackArrangement) -> ViewInputs {
        var inputs = arranged(arrangement)
        inputs.isLazy = isInScrollView
        return inputs
    }

    /// These inputs for a section, whose stack is as lazy as the one around it.
    @_spi(Host) public func passingLaziness() -> ViewInputs {
        var inputs = self
        inputs.passesLaziness = true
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
