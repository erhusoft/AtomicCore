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
    private var scope: LifecycleScope?
    private let goesFirst: Bool
    /// Where the first alternative goes among the elements of the container.
    private var slot: LifecycleSlot?

    /// An alternative that is on its way out. If it is shown again before it is over, it is still the same one.
    private struct Leaving {
        let key: AnyHashable
        let subgraph: Subgraph
        let outputs: ViewOutputs
        let scope: LifecycleScope?
    }
    private var leaving: [Leaving] = []
    private var observingOwner = false

    /// Maximum detached branch subgraphs retained inside a lazy stack, matching SwiftUI's `LazyLayoutViewCache` reuse
    /// [O: AtomicUI/Probes, `random-identity`].
    private static let lazyCacheLimit = 16

    init(place: RowPlace?, goesFirst: Bool, slot: LifecycleSlot?) {
        self.place = place
        self.goesFirst = goesFirst
        self.slot = slot
    }

    /// Takes the alternative there is out of the tree, and lets it go when nothing of it is on the screen.
    private func leave(_ key: AnyHashable, in inputs: ViewInputs) {
        scope?.hasLeft = true
        guard let subgraph, subgraph.isValid else { return }
        if !goesFirst, inputs.isInLazyStack {
            if inputs.owner != inputs.owner.graph.rootSubgraph { inputs.owner.removeChild(subgraph) }
            leaving.removeAll { $0.key == key }
            leaving.append(Leaving(key: key, subgraph: subgraph, outputs: outputs, scope: scope))
            while leaving.count > Self.lazyCacheLimit {
                let evicted = leaving.removeFirst()
                if evicted.subgraph.isValid, evicted.subgraph != self.subgraph { evicted.subgraph.invalidate() }
            }
            if !observingOwner {
                observingOwner = true
                _ = inputs.owner.addObserver { [weak self] in
                    guard let self else { return }
                    let pending = self.leaving
                    self.leaving.removeAll()
                    for item in pending where item.subgraph.isValid && item.subgraph != self.subgraph {
                        item.subgraph.invalidate()
                    }
                }
            }
            return
        }
        guard !goesFirst, let host = inputs.base.host, host.showsDepartures else { return subgraph.invalidate() }
        if inputs.owner != inputs.owner.graph.rootSubgraph { inputs.owner.removeChild(subgraph) }
        leaving.append(Leaving(key: key, subgraph: subgraph, outputs: outputs, scope: scope))
        host.whenDeparturesEnd { [weak self] in
            if subgraph.isValid, self?.subgraph != subgraph { subgraph.invalidate() }
            self?.leaving.removeAll { !$0.subgraph.isValid }
        }
    }

    /// Whether the alternative was still on its way out, and is there again.
    private func bringBack(_ key: AnyHashable, in inputs: ViewInputs) -> Bool {
        guard let index = leaving.firstIndex(where: { $0.key == key && $0.subgraph.isValid }) else { return false }
        let back = leaving.remove(at: index)
        if inputs.owner != inputs.owner.graph.rootSubgraph { inputs.owner.addChild(back.subgraph) }
        back.scope?.hasLeft = false
        (subgraph, outputs, scope) = (back.subgraph, back.outputs, back.scope)
        return true
    }

    func show(_ key: AnyHashable, inputs: ViewInputs, make: (ViewInputs) -> ViewOutputs) {
        guard self.key != key else { return }
        if let old = self.key { leave(old, in: inputs) }
        self.key = key
        generation &+= 1
        if bringBack(key, in: inputs) { return }
        let graph = inputs.owner.graph
        let child = Subgraph(graph: graph)
        if inputs.owner != graph.rootSubgraph {
            inputs.owner.addChild(child)
        }
        subgraph = child
        var childInputs = inputs.owned(by: child, slot: slot, goesFirst: goesFirst)
        slot = nil
        scope = childInputs.departing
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
///   - goesFirst: Whether an alternative is gone before the next one comes, for the views in them.
///   - make: Builds the outputs of an alternative, creating its attributes in the given inputs' owner.
/// - Returns: Outputs whose values are those of the alternative currently selected.
func makeBranchOutputs(
    inputs: ViewInputs,
    selection: @escaping () -> AnyHashable,
    goesFirst: Bool = false,
    make: @escaping (AnyHashable, ViewInputs) -> ViewOutputs
) -> ViewOutputs {
    let state = BranchState(place: inputs.rowScope?.next(), goesFirst: goesFirst, slot: inputs.newSlot())
    let empty = LayoutEngineBox.nothing()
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
