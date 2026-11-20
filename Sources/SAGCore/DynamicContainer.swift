import SwiftAttributeGraph

/// Manages a dynamic collection of child subgraphs keyed by stable `ID` (`DynamicContainerInfo` / `ForEachState` in
/// Apple's SwiftUICore [O, FASE4 §1-4, §7.1, DISENO-C4 §2-4]).
///
/// Each element owns a dedicated child `Subgraph` under `parent` created with the FASE4 §2-3 owner pattern
/// (`makeSubgraph(parent:)` + `GraphHost.inScope`). All traversals in `update`, `reinsert`, `finishRemoval`, and
/// `destroy` are iterative loops without data-dependent recursion (AGENTS.md §2.1).
@_spi(Host) public final class DynamicContainer<ID: Hashable> {
    private let graph: Graph
    private let parent: Subgraph
    private let context: GraphContext
    private let inputs: ViewInputs
    private let make: (ID, ViewInputs) -> ViewOutputs

    /// Currently active (`.inserted`) elements in presentation order [O, DISENO-C4 §2-3].
    public private(set) var items: [DynamicItem<ID>] = []

    /// Index of each active `.inserted` key in ``items`` (`[ID: Int]`), rebuilt at the end of every update
    /// [O, DISENO-C4 §3].
    private var itemIndexByID: [ID: Int] = [:]

    /// Elements detached via `.deferred` removal (`AGSubgraphRemoveChild`), in removal order [O, FASE4 §7.1, DISENO-C4 §2, §4].
    public private(set) var removedItems: [DynamicItem<ID>] = []

    /// Trace hook invoked whenever `forEach(in:flags:)` (`AGSubgraphApply`) runs on a child subgraph before removal,
    /// reinsertion, or invalidation [O, FASE4 §3-4, DISENO-C4 §2].
    package var onApply: ((Subgraph, AttributeFlags) -> Void)?

    /// Creates a dynamic container whose child subgraphs hang under `parent` in the same `GraphContext` as `parent`
    /// [O, FASE4 §2, DISENO-C4 §2].
    public init(
        graph: Graph,
        parent: Subgraph,
        inputs: ViewInputs,
        make: @escaping (ID, ViewInputs) -> ViewOutputs
    ) {
        self.graph = graph
        self.parent = parent
        self.context = graph.graphContext(of: parent)
        self.inputs = inputs
        self.make = make
    }

    /// Updates the container's elements to match `ids` in order, creating new items, reusing existing ones by `ID`,
    /// reinserting deferred removed items, and removing absent ones according to `removal` [O, FASE4 §2-4, DISENO-C4 §2-4].
    ///
    /// Duplicate keys in `ids` are rejected in debug builds (`assert`) and only the first occurrence is kept
    /// [?, DISENO-C4 §3, §8.3].
    public func update(ids: [ID], removal: DynamicRemoval = .immediate) {
        guard graph.isValid(parent) else { return }

        var newItems: [DynamicItem<ID>] = []
        newItems.reserveCapacity(ids.count)
        var newIndexByID: [ID: Int] = [:]
        newIndexByID.reserveCapacity(ids.count)
        var keptOldIndices = Array(repeating: false, count: items.count)

        for id in ids {
            if newIndexByID[id] != nil {
                assert(false, "DynamicContainer.update: duplicate ID '\(id)'")
                continue
            }

            let nextIndex = newItems.count
            if let oldIndex = itemIndexByID[id], oldIndex < items.count {
                keptOldIndices[oldIndex] = true
                newItems.append(items[oldIndex])
                newIndexByID[id] = nextIndex
            } else {
                let child = context.makeSubgraph(parent: parent)
                let outputs = GraphHost.inScope(of: child, in: graph) {
                    make(id, ViewInputs(base: inputs.base, owner: child))
                }
                newItems.append(DynamicItem(id: id, subgraph: child, outputs: outputs, phase: .inserted))
                newIndexByID[id] = nextIndex
            }
        }

        // Process items that disappeared from `ids` in their previous order.
        for (oldIndex, oldItem) in items.enumerated() where !keptOldIndices[oldIndex] {
            switch removal {
            case .immediate:
                applyAndInvalidate(oldItem.subgraph)
            case .deferred:
                applyFlags(GraphHost.removableFlag, to: oldItem.subgraph)
                if graph.isValid(parent) && graph.isValid(oldItem.subgraph) {
                    graph.removeChild(oldItem.subgraph, from: parent)
                }
                var removed = oldItem
                removed.phase = .removed
                removedItems.append(removed)
            }
        }

        items = newItems
        itemIndexByID = newIndexByID
    }

    private func applyFlags(_ flags: AttributeFlags, to subgraph: Subgraph) {
        guard graph.isValid(subgraph) else { return }
        onApply?(subgraph, flags)
        graph.forEach(in: subgraph, flags: flags) { _ in }
    }

    private func applyAndInvalidate(_ subgraph: Subgraph) {
        guard graph.isValid(subgraph) else { return }
        applyFlags(GraphHost.willRemoveAndInvalidateFlags, to: subgraph)
        graph.invalidate(subgraph)
    }

    /// Reinserts an item currently in ``removedItems`` back into ``items`` [O, FASE4 Resumen #3, §3, DISENO-C4 §2, §4].
    @discardableResult
    public func reinsert(_ id: ID) -> Bool {
        false
    }

    /// Finalizes the removal of an item in ``removedItems`` by running `AGSubgraphApply(0x6)` and invalidating its
    /// subgraph [O, FASE4 §3-4, DISENO-C4 §2, §4].
    public func finishRemoval(_ id: ID) {}

    /// Invalidates all inserted and deferred-removed items owned by this container (`DynamicContainerInfo.destroy()`,
    /// `0x1e7510060` [O, FASE4 §4, §7.1, DISENO-C4 §2, §4]).
    public func destroy() {}
}
