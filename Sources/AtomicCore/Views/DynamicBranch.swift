import AtomicGraph

/// Which alternative of a structural branch is showing, plus the outputs built for it.
///
/// Each alternative lives in its own child subgraph of the branch owner, which is invalidated when another one takes
/// its place.
private final class BranchState {
    var key: AnyHashable?
    var generation: UInt32 = 0
    var subgraph: Subgraph?
    var outputs = ViewOutputs()
    private var place: RowPlace?

    init(place: RowPlace?) {
        self.place = place
    }

    func show(_ key: AnyHashable, inputs: ViewInputs, make: (ViewInputs) -> ViewOutputs) {
        guard self.key != key else { return }
        self.key = key
        generation &+= 1

        if let subgraph, subgraph.isValid {
            subgraph.invalidate()
        }
        let graph = inputs.owner.graph
        let child = Subgraph(graph: graph)
        if inputs.owner != graph.rootSubgraph {
            inputs.owner.addChild(child)
        }
        subgraph = child
        var childInputs = inputs.owned(by: child)
        childInputs.rowScope = place?.scope(for: key, subgraph: child)
        place?.forget()
        outputs = GraphHost.inScope(of: child, in: graph) {
            make(childInputs)
        }
    }
}

/// Rebuilds the branch when the selected alternative changes; its value identifies the outputs now in place.
private struct BranchRule: Rule {
    let state: BranchState
    let inputs: ViewInputs
    let selection: () -> AnyHashable
    let make: (AnyHashable, ViewInputs) -> ViewOutputs

    var value: UInt32 {
        let key = selection()
        state.show(key, inputs: inputs) { make(key, $0) }
        return state.generation
    }
}

private struct BranchLayoutRule: Rule {
    let branch: Attribute<UInt32>
    let state: BranchState
    let empty: LayoutEngineBox

    var value: LayoutComputer {
        let generation = branch.value
        return state.outputs[LayoutOutputKey.self]?.value
            ?? LayoutComputer(engine: empty, generation: generation)
    }
}

/// Builds view outputs that follow a structural choice, such as `if`/`else` or an optional view.
/// - Parameters:
///   - inputs: The inputs of the branching view.
///   - selection: Reads the key of the alternative to show; it must register the dependency that changes it.
///   - make: Builds the outputs of an alternative, creating its attributes in the given inputs' owner.
/// - Returns: Outputs whose values are those of the alternative currently selected.
func makeBranchOutputs(
    inputs: ViewInputs,
    selection: @escaping () -> AnyHashable,
    make: @escaping (AnyHashable, ViewInputs) -> ViewOutputs
) -> ViewOutputs {
    let state = BranchState(place: inputs.rowScope?.next())
    let empty = LayoutEngineBox { _ in LayoutSize(width: 0, height: 0) }
    var outputs = ViewOutputs()
    inputs.owner.apply {
        let branch = Attribute(BranchRule(state: state, inputs: inputs, selection: selection, make: make))
        outputs[PreferenceOutputKey.self] = makeCombinedPreferences(in: inputs.owner) {
            _ = branch.value
            return [state.outputs[PreferenceOutputKey.self]]
        }
        let layout = Attribute(BranchLayoutRule(branch: branch, state: state, empty: empty))
        setNode(layout, in: &outputs, owner: inputs.owner)
    }
    return outputs
}

/// The content of one alternative: follows its source while selected and keeps the last content otherwise, so that
/// an evaluation before the old subgraph is released cannot find it missing.
struct BranchContentRule<Source, Content>: StatefulRule {
    typealias Value = Content

    let source: Attribute<Source>
    let extract: (Source) -> Content?

    mutating func updateValue() {
        if let content = extract(source.value) {
            value = content
        } else {
            precondition(hasValue, "branch content requested before its alternative was selected")
        }
    }
}
