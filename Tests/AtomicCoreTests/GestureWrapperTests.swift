import Testing
@_spi(Host) import AtomicCore
import AtomicGraph

@Suite("GestureWrapperTests")
@MainActor
struct GestureWrapperTests {
    /// C11 step 2 (DISENO-C11 D2, corrected by the oracle): a wrapper with a secondary parent is invalidated as soon as
    /// either parent is invalidated [O, subgraph-add-child-secondary-parent(-reverse)].
    @Test
    func step2WrapperIsInvalidatedByEitherParent() {
        let gestures = GestureHost()
        let graph = gestures.graph
        let primary = Subgraph(graph: graph)
        let secondary = Subgraph(graph: graph)
        let wrapper = Subgraph(graph: graph)
        primary.addChild(wrapper)
        secondary.addChild(wrapper)
        #expect(wrapper.isValid)

        secondary.invalidate()
        #expect(wrapper.isValid == false)
    }
}
