import Testing
@_spi(Host) import SAGCore
import SwiftAttributeGraph

@Suite("GestureWrapperTests")
struct GestureWrapperTests {
    /// C11 step 2 (DISENO-C11 D2, corrected by the oracle): a wrapper with a secondary parent is invalidated as soon as
    /// either parent is invalidated [O, subgraph-add-child-secondary-parent(-reverse)].
    @Test
    func step2WrapperIsInvalidatedByEitherParent() {
        let gestures = GestureHost()
        let graph = gestures.graph
        let primary = graph.makeSubgraph()
        let secondary = graph.makeSubgraph()
        let wrapper = graph.makeSubgraph()
        graph.addChild(wrapper, to: primary)
        graph.addChild(wrapper, to: secondary)
        #expect(graph.isValid(wrapper))

        graph.invalidate(secondary)
        #expect(graph.isValid(wrapper) == false)
    }
}
