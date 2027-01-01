import AtomicGraph

/// A view that produces one set of outputs per element.
protocol RowProducingView {
    /// Builds outputs that follow the current value of the view.
    /// - Parameters:
    ///   - source: Reads the current view, registering the dependency that changes it.
    ///   - arrangement: Where each row goes, or `nil` to leave the rows where they are, as a tuple does.
    ///   - inputs: The inputs of the view.
    static func makeRows(
        source: @escaping () -> Self,
        arrangement: StackArrangement?,
        inputs: ViewInputs
    ) -> ViewOutputs
}

/// The elements of one evaluation of a `ForEach`, indexed by identity.
private struct RowIndex<Element, ID: Hashable, Content> {
    var ids: [ID] = []
    var elements: [ID: Element] = [:]
    /// Where each identity is over a range, whose rows are told apart by their place.
    var places: [ID: Int] = [:]
    var content: (Element) -> Content
}

/// Indexes the data once per change, keeping the first element of each identity.
private struct RowIndexRule<Data: RandomAccessCollection, ID: Hashable, Content: View>: Rule {
    let source: () -> ForEach<Data, ID, Content>
    let observation: BodyObservation

    var value: RowIndex<Data.Element, ID, Content> {
        observation.track { indexed() }
    }

    private func indexed() -> RowIndex<Data.Element, ID, Content> {
        let forEach = source()
        var index = RowIndex<Data.Element, ID, Content>(content: forEach.content)
        guard let identifier = forEach.idGenerator else { return index }
        let isRange = Data.self == Range<Int>.self
        for element in forEach.data {
            let id = element[keyPath: identifier]
            if index.elements[id] == nil {
                if isRange { index.places[id] = index.ids.count }
                index.ids.append(id)
                index.elements[id] = element
            }
        }
        return index
    }
}

/// The view of one row. It keeps its last content once its element is gone, until the row is released.
private struct RowContentRule<Element, ID: Hashable, Content: View>: StatefulRule {
    typealias Value = Content

    let index: Attribute<RowIndex<Element, ID, Content>>
    let id: ID
    let observation: BodyObservation

    mutating func updateValue() {
        let index = index.value
        if let element = index.elements[id] {
            value = observation.track { index.content(element) }
        } else {
            precondition(hasValue, "row content requested for an element that does not exist")
        }
    }
}

private final class RowsState<ID: Hashable> {
    var container: DynamicContainer<ID>?
    var generation: UInt32 = 0
}

/// Creates and releases rows to match the identities in the data.
private struct RowsRule<Element, ID: Hashable, Content: View>: Rule {
    let index: Attribute<RowIndex<Element, ID, Content>>
    let state: RowsState<ID>
    weak var host: GraphHost?
    let retainRemoved: Bool

    var value: UInt32 {
        let ids = index.value.ids
        // An explicit ID can return to the same place in a lazy stack with its old state
        // [O: AtomicUI/Probes, `random-identity`, case 177].
        if retainRemoved, let container = state.container {
            container.update(ids: ids, removal: .deferred)
            container.finishRemovals(keepingMostRecent: 16)
        } else if let host, host.showsDepartures, host.currentChangeAnimation != nil, let container = state.container {
            // Those that leave with an animation may come back before it is over, and are still the same ones.
            let before = container.removedItems.count
            container.update(ids: ids, removal: .deferred)
            if container.removedItems.count > before {
                host.whenDeparturesEnd { [weak container] in container?.finishRemovals() }
            }
        } else {
            state.container?.update(ids: ids)
        }
        state.generation &+= 1
        return state.generation
    }
}

extension ForEach: RowProducingView where Content: View {
    static func makeRows(
        source: @escaping () -> Self,
        arrangement: StackArrangement?,
        inputs: ViewInputs
    ) -> ViewOutputs {
        if inputs.isLazy, let arrangement { return lazyRowOutputs(source: source, arrangement: arrangement, inputs: inputs) }
        return arrangeOutputs(
            rowOutputs(source: source, inputs: inputs, retainRemoved: inputs.isInLazyStack),
            as: arrangement, inputs: inputs
        )
    }

    /// The only row, as it is: it is proposed what its container is.
    static func makeSingleRow(source: @escaping () -> Self, inputs: ViewInputs) -> ViewOutputs {
        let current = rowOutputs(source: source, inputs: inputs, retainRemoved: inputs.isInLazyStack, isBranchSource: true)
        var outputs = makeNodeOutputs(in: inputs.owner) {
            childEngine(current().first?[LayoutOutputKey.self])
        }
        setCombinedPreferences(into: &outputs, in: inputs.owner, hasViewReaders: inputs.requestedPreferences != nil, parts: current)
        return outputs
    }

    /// Makes the rows, and returns a way to read the ones there are.
    private static func rowOutputs(
        source: @escaping () -> Self, inputs: ViewInputs, retainRemoved: Bool = false, isBranchSource: Bool = false
    ) -> () -> [ViewOutputs] {
        let owner = inputs.owner
        let index = rowIndex(source: source, inputs: inputs)
        let state = RowsState<ID>()
        state.container = container(of: index, inputs: inputs, isBranchSource: isBranchSource)
        let rows = owner.apply {
            Attribute(RowsRule(index: index, state: state, host: inputs.base.host, retainRemoved: retainRemoved))
        }
        let current: () -> [ViewOutputs] = {
            _ = rows.value
            return state.container?.items.map(\.outputs) ?? []
        }
        return current
    }

    /// Makes only the rows that a scroll view asks for.
    private static func lazyRowOutputs(
        source: @escaping () -> Self, arrangement: StackArrangement, inputs: ViewInputs
    ) -> ViewOutputs {
        let index = rowIndex(source: source, inputs: inputs)
        let explicitID: ((ID) -> AnyHashable?)? = Content.self is any _ExplicitlyIdentified.Type ? { id in
            let index = index.value
            return index.elements[id].flatMap { (index.content($0) as? any _ExplicitlyIdentified)?._explicitID }
        } : nil
        return makeLazyRowOutputs(ids: { index.value.ids }, explicitID: explicitID, arrangement: arrangement,
                                  inputs: inputs) { made in container(of: index, inputs: inputs, made: made) }
    }

    private static func rowIndex(
        source: @escaping () -> Self, inputs: ViewInputs
    ) -> Attribute<RowIndex<Data.Element, ID, Content>> {
        // The data may come from an observable object too.
        let dataObservation = BodyObservation(host: inputs.base.host)
        let index = inputs.owner.apply { Attribute(RowIndexRule(source: source, observation: dataObservation)) }
        dataObservation.attach(index)
        return index
    }

    private static func container(
        of index: Attribute<RowIndex<Data.Element, ID, Content>>,
        inputs: ViewInputs,
        made: MadeRows<ID>? = nil,
        isBranchSource: Bool = false
    ) -> DynamicContainer<ID> {
        let owner = inputs.owner
        var inputs = inputs
        // Each lazy row has its own.
        if made != nil { inputs.rowScope = nil }
        // Asked once for the type, not for each row at each layout.
        let hasExplicitTag = Content.self is any _HasExplicitTag.Type
        return DynamicContainer<ID>(
            graph: owner.graph,
            parent: owner,
            inputs: inputs,
            isBranchSource: isBranchSource
        ) { [weak made] id, inputs in
            var childInputs = inputs
            if let made { childInputs.rowScope = made.scope(for: id, subgraph: inputs.owner) }
            if !_viewVaries(Content.self) { childInputs.noteElement() }
            let observation = BodyObservation(host: childInputs.base.host)
            let row = childInputs.owner.apply {
                Attribute(RowContentRule(index: index, id: id, observation: observation))
            }
            observation.attach(row)
            var outputs = Content._makeView(view: _GraphValue(value: row), inputs: childInputs)
            let environment = childInputs.base.environment
            wrapNode(&outputs, owner: childInputs.owner) { child in
                let values = environment.value
                var result = child
                if values._optionSelection != nil, !hasExplicitTag {
                    result = wrapOptionNode(result, tag: AnyHashable(id), identity: UInt64(row.id.rawValue), values: values)
                }
                if values._marksScrollTargets {
                    result = result.changingFirst { markScrollTarget($0, id: AnyHashable(id), identity: UInt64(row.id.rawValue)) }
                }
                // A row's identity is its tag, as for the symbols of a canvas; over a range, it is its place
                // [O: AtomicUI/Probes, `canvases`].
                if result.layoutValues[NodeTag.self] == nil, !hasExplicitTag {
                    let place = index.value.places[id]
                    result.layoutValues[NodeTag.self] = place.map { AnyHashable($0) } ?? AnyHashable(id)
                }
                return result
            }
            return outputs
        }
    }
}
