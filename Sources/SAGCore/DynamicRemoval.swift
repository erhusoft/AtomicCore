/// Removal policy when an element disappears from a ``DynamicContainer`` (`DynamicContainerInfo.eraseItem` two branches
/// [O, FASE4 Resumen #3, §3, §7.1, DISENO-C4 §2, §4]).
@_spi(Host) public enum DynamicRemoval: Equatable, Sendable {
    /// Immediate removal: `AGSubgraphApply(0x6)` (`willRemoveAndInvalidateFlags`) followed by `AGSubgraphInvalidate`
    /// (`0x1e750fc7c/88` [O, FASE4 §7.1]).
    case immediate

    /// Deferred removal: `AGSubgraphApply(0x2)` (`removableFlag`) followed by `AGSubgraphRemoveChild` (`0x1e750fd08/18`
    /// [O, FASE4 §7.1]), retaining the item in ``DynamicContainer/removedItems`` so it can be reinserted or finalized.
    case deferred
}
