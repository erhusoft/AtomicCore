/// Lifecycle phase of an element in a ``DynamicContainer`` [O, FASE4 Resumen #3, §3-4, DISENO-C4 §2].
@_spi(Host) public enum DynamicItemPhase: Equatable, Sendable {
    /// Linked as a child of the container's parent subgraph (`AGSubgraphAddChild` [O, FASE4 §2]).
    case inserted

    /// Unlinked from the parent subgraph via `AGSubgraphRemoveChild` (`DynamicContainerInfo.eraseItem` deferred branch
    /// [O, FASE4 §7.1]), waiting to be reinserted (`unremoveItem`) or invalidated (`finishRemoval` / `destroy`).
    case removed
}
