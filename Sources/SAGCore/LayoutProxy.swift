import SwiftAttributeGraph

/// Reads a child's layout computer with an explicit reader and measures it [O, FASE7 §2 `LayoutProxy.size(in:)`, which
/// uses `AGGraphGetInputValue` with the proxy's reader].
@_spi(Host) public struct LayoutProxy {
    private let graph: Graph
    private let child: Attribute<LayoutComputer>
    private let reader: AnyAttribute

    /// Creates a proxy that registers dependencies on `child` against `reader`.
    @_spi(Host) public init(graph: Graph, child: Attribute<LayoutComputer>, reader: AnyAttribute) {
        self.graph = graph
        self.child = child
        self.reader = reader
    }

    /// The child's size for `proposal`.
    @_spi(Host) public func size(in proposal: ProposedLayoutSize) -> LayoutSize {
        let computer = graph.inputValue(of: child, for: reader)
        return computer.engine.size(proposal)
    }
}
