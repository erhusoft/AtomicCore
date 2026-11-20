import SwiftAttributeGraph

/// Measures the root layout computer from outside any rule, after the graph is up to date [O, FASE7 §4
/// `SizeThatFitsMeasurer.measure`, which reads the root with `GetWeakValue`].
@_spi(Host) public enum SizeThatFitsMeasurer {
    /// The size of `root` for `proposal`.
    @_spi(Host) public static func measure(root: Attribute<LayoutComputer>, in graph: Graph,
                                           proposal: ProposedLayoutSize) -> LayoutSize {
        graph.value(of: root).engine.size(proposal)
    }
}
