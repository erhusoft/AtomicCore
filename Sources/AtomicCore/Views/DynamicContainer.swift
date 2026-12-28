import AtomicGraph

/// Manages a dynamic collection of child subgraphs keyed by stable `ID` (`DynamicContainerInfo` / `ForEachState` in
/// Apple's SwiftUICore [O, FASE4 §1-4, §7.1, DISENO-C4 §2-4]).
///
/// Each element owns a dedicated child `Subgraph` under `parent` created with the FASE4 §2-3 owner pattern
/// (`makeSubgraph(parent:)` + `GraphHost.inScope`). All traversals in `update`, `reinsert`, `finishRemoval`, and
/// `destroy` are iterative loops without data-dependent recursion (AGENTS.md §2.1).
///
/// To prevent detached `.removed` subgraphs from leaking if `parent` is invalidated before their removal finishes,
/// `DynamicContainer` observes `parent` via `Graph.observe(_:onInvalidate:)` and invalidates any pending `removedItems`
/// when `parent` is invalidated [O, FASE4 §7.1, DISENO-C4 §4, §8.2].
@_spi(Host) public final class DynamicContainer<ID: Hashable> {
    private let graph: Graph
    private let parent: Subgraph
    private let inputs: ViewInputs
    private let make: (ID, ViewInputs) -> ViewOutputs
    private var parentObserverID: ObserverID?
    /// Where the elements are in a row of a lazy stack.
    private var place: RowPlace?

    /// Currently active (`.inserted`) elements in presentation order [O, DISENO-C4 §2-3].
    public private(set) var items: [DynamicItem<ID>] = []

    /// Index of each active `.inserted` key in ``items`` (`[ID: Int]`), rebuilt at the end of every update
    /// [O, DISENO-C4 §3].
    private var itemIndexByID: [ID: Int] = [:]

    /// Elements detached via `.deferred` removal (`AGSubgraphRemoveChild`), in removal order [O, FASE4 §7.1, DISENO-C4 §2, §4].
    public private(set) var removedItems: [DynamicItem<ID>] = []

    /// O(1) index of each deferred-removed key in ``removedItems`` (`[ID: Int]`), matching Apple's `indexMap` design.
    private var removedIndexByID: [ID: Int] = [:]

    /// Trace hook invoked whenever `forEach(in:flags:)` (`AGSubgraphApply`) runs on a child subgraph before removal,
    /// reinsertion, or invalidation [O, FASE4 §3-4, DISENO-C4 §2].
    package var onApply: ((Subgraph, AttributeFlags) -> Void)?

    /// Where the first elements go among the others of the container around.
    private var slot: LifecycleSlot?
    /// Whether this container represents a single-item branch source (`.id(...)`) rather than a `ForEach`.
    private let isBranchSource: Bool
    private var initialBox: InitialVaryingBox?
    private var hasMounted = false

    /// Creates a dynamic container whose child subgraphs hang under `parent` in the same `GraphContext` as `parent`
    /// [O, FASE4 §2, DISENO-C4 §2].
    public init(
        graph: Graph,
        parent: Subgraph,
        inputs: ViewInputs,
        isBranchSource: Bool = false,
        make: @escaping (ID, ViewInputs) -> ViewOutputs
    ) {
        self.graph = graph
        self.parent = parent
        self.isBranchSource = isBranchSource
        self.initialBox = inputs.initialVaryingBox
        var listed = inputs.listed()
        _ = listed.ensureRemovalGroup()
        self.inputs = listed
        slot = self.inputs.newSlot()
        self.inputs.noteVarying()
        self.make = make
        place = inputs.rowScope?.next()
        if parent.isValid {
            self.parentObserverID = parent.addObserver { [weak self] in
                self?.handleParentInvalidation()
            }
        }
    }

    deinit {
        if let id = parentObserverID, parent.isValid {
            parent.removeObserver(id)
        }
    }

    /// Updates the container's elements to match `ids` in order, creating new items, reusing existing ones by `ID`,
    /// reinserting deferred removed items, and removing absent ones according to `removal` [O, FASE4 §2-4, DISENO-C4 §2-4].
    ///
    /// Duplicate keys in `ids` are rejected in debug builds (`assert`) and only the first occurrence is kept
    /// [?, DISENO-C4 §3, §8.3].
    public func update(ids: [ID], removal: DynamicRemoval = .immediate) {
        update(ids: ids) { _ in removal }
    }

    /// The same, asking `removal` how each of the elements that are gone goes.
    func update(ids: [ID], removal: (ID) -> DynamicRemoval) {
        guard parent.isValid else { return }
        defer { slot = nil }

        var newItems: [DynamicItem<ID>] = []
        newItems.reserveCapacity(ids.count)
        var newIndexByID: [ID: Int] = [:]
        newIndexByID.reserveCapacity(ids.count)
        var keptOldIndices = Array(repeating: false, count: items.count)
        let group = inputs.container?.removalGroup
        let isFirst = !hasMounted
        hasMounted = true

        // Precompute which old items stay so source slots of departing items detach before new items attach,
        // matching SwiftUI's `ForEachState`/`DynamicViewList` -> `DynamicContainerInfo` order
        // [O: AtomicUI/Probes, `closing`, `transitions`].
        if !isFirst, let group, !items.isEmpty {
            var incoming = Set<ID>(minimumCapacity: ids.count)
            for id in ids { incoming.insert(id) }
            for oldItem in items where !incoming.contains(oldItem.id) {
                if let sourceSlot = oldItem.sourceSlot { group.remove(sourceSlot) }
            }
        }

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
            } else if var reinserted = takeAndReinsertRemovedItem(for: id) {
                if let group {
                    let sourceSlot = RemovalSlot()
                    reinserted.sourceSlot = sourceSlot
                    group.add(sourceSlot)
                    if let itemSlot = reinserted.itemSlot {
                        if isBranchSource { group.deferAdd(itemSlot) } else { group.add(itemSlot) }
                    }
                }
                newItems.append(reinserted)
                newIndexByID[id] = nextIndex
            } else {
                let parentGraph = parent.graph
                let child = Subgraph(graph: parentGraph)
                if parent != parentGraph.rootSubgraph {
                    parent.addChild(child)
                }
                let sourceSlot = group != nil ? RemovalSlot() : nil
                let itemSlot = group != nil ? RemovalSlot() : nil
                var childInputs = inputs.owned(by: child, slot: slot, isRow: true, removalSlot: itemSlot)
                childInputs.rowScope = place?.scope(for: AnyHashable(id), subgraph: child)
                let outputs = GraphHost.inScope(of: child, in: graph) {
                    make(id, childInputs)
                }
                var item = DynamicItem(id: id, subgraph: child, outputs: outputs, phase: .inserted)
                item.scope = childInputs.departing
                item.sourceSlot = sourceSlot
                item.itemSlot = itemSlot
                if let group {
                    if isFirst, let box = initialBox {
                        if isBranchSource {
                            if let sourceSlot { box.sources.append(sourceSlot) }
                            if let itemSlot { box.entries.append(.single(itemSlot)) }
                        } else {
                            if let sourceSlot { box.entries.append(.single(sourceSlot)) }
                            if let itemSlot { box.entries.append(.single(itemSlot)) }
                        }
                    } else if isFirst || !isBranchSource {
                        if let sourceSlot { group.add(sourceSlot) }
                        if let itemSlot { group.add(itemSlot) }
                    } else {
                        if let sourceSlot { group.add(sourceSlot) }
                        if let itemSlot { group.deferAdd(itemSlot) }
                    }
                }
                newItems.append(item)
                newIndexByID[id] = nextIndex
            }
        }
        initialBox = nil

        // Process items that disappeared from `ids` in their previous order.
        for (oldIndex, oldItem) in items.enumerated() where !keptOldIndices[oldIndex] {
            oldItem.scope?.hasLeft = true
            if let group, let itemSlot = oldItem.itemSlot {
                if isBranchSource { group.deferRemove(itemSlot) } else { group.remove(itemSlot) }
            }
            switch removal(oldItem.id) {
            case .immediate:
                applyAndInvalidate(oldItem.subgraph)
            case .deferred:
                applyFlags(GraphHost.removableFlag, to: oldItem.subgraph)
                if parent.isValid && oldItem.subgraph.isValid {
                    parent.removeChild(oldItem.subgraph)
                }
                var removed = oldItem
                removed.phase = .removed
                removedIndexByID[removed.id] = removedItems.count
                removedItems.append(removed)
            }
        }

        place?.forget()
        items = newItems
        itemIndexByID = newIndexByID
    }

    /// Reinserts an item currently in ``removedItems`` back into ``items`` (`DynamicContainerInfo.unremoveItem`:
    /// `AGSubgraphAddChild` + `AGSubgraphApply(0x2)` [O, FASE4 Resumen #3, §3, DISENO-C4 §2, §4]).
    @discardableResult
    public func reinsert(_ id: ID) -> Bool {
        guard parent.isValid, let reinserted = takeAndReinsertRemovedItem(for: id) else {
            return false
        }
        let nextIndex = items.count
        items.append(reinserted)
        itemIndexByID[id] = nextIndex
        return true
    }

    /// Finalizes the removal of an item in ``removedItems`` by running `AGSubgraphApply(0x6)` and invalidating its
    /// subgraph in O(1) [O, FASE4 §3-4, DISENO-C4 §2, §4].
    public func finishRemoval(_ id: ID) {
        guard let idx = removeDeferredItemIndex(for: id) else { return }
        let removed = removedItems.remove(at: idx)
        applyAndInvalidate(removed.subgraph)
    }

    /// Finalizes all the removals that wait.
    func finishRemovals() {
        for id in removedItems.reversed().map(\.id) { finishRemoval(id) }
    }

    /// Releases the oldest detached items when the retained set exceeds its limit.
    func finishRemovals(keepingMostRecent limit: Int) {
        guard removedItems.count > limit else { return }
        let excess = removedItems.prefix(removedItems.count - limit).map(\.id)
        for id in excess { finishRemoval(id) }
    }

    /// Invalidates all inserted and deferred-removed items owned by this container (`DynamicContainerInfo.destroy()`,
    /// `0x1e7510060` [O, FASE4 §4, §7.1, DISENO-C4 §2, §4]).
    public func destroy() {
        if let id = parentObserverID, parent.isValid {
            parent.removeObserver(id)
        }
        parentObserverID = nil

        let currentItems = items
        let currentRemoved = removedItems
        items.removeAll()
        itemIndexByID.removeAll()
        removedItems.removeAll()
        removedIndexByID.removeAll()

        for item in currentItems {
            applyAndInvalidate(item.subgraph)
        }
        for item in currentRemoved {
            applyAndInvalidate(item.subgraph)
        }
    }

    private func removeDeferredItemIndex(for id: ID) -> Int? {
        guard let idx = removedIndexByID.removeValue(forKey: id) else {
            return nil
        }
        // Update indices of all subsequent items
        for i in (idx + 1)..<removedItems.count {
            removedIndexByID[removedItems[i].id] = i - 1
        }
        return idx
    }

    private func takeAndReinsertRemovedItem(for id: ID) -> DynamicItem<ID>? {
        guard let removedIdx = removeDeferredItemIndex(for: id) else {
            return nil
        }
        var item = removedItems.remove(at: removedIdx)
        guard item.subgraph.isValid, parent.isValid else {
            return nil
        }
        parent.addChild(item.subgraph)
        item.scope?.hasLeft = false
        applyFlags(GraphHost.removableFlag, to: item.subgraph)
        item.phase = .inserted
        return item
    }

    private func handleParentInvalidation() {
        parentObserverID = nil
        let pendingRemoved = removedItems
        items.removeAll()
        itemIndexByID.removeAll()
        removedItems.removeAll()
        removedIndexByID.removeAll()

        for item in pendingRemoved where item.subgraph.isValid {
            item.subgraph.invalidate()
        }
    }

    private func applyFlags(_ flags: AttributeFlags, to subgraph: Subgraph) {
        guard subgraph.isValid else { return }
        onApply?(subgraph, flags)
        subgraph.forEach(flags) { _ in }
    }

    private func applyAndInvalidate(_ subgraph: Subgraph) {
        guard subgraph.isValid else { return }
        applyFlags(GraphHost.willRemoveAndInvalidateFlags, to: subgraph)
        subgraph.invalidate()
    }
}
