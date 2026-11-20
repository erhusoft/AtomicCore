import Testing
@_spi(Host) import SAGCore
import SwiftAttributeGraph

@Suite("GestureDepthTests")
struct GestureDepthTests {
    /// C11 step 6 (DISENO-C11 §5.6): many wrappers under one gesture host, without recursion. The wrappers are flat
    /// siblings with a secondary parent, which measures breadth, not depth.
    @Test
    func step6ManyWrappersAreCreatedAndInvalidatedWithoutRecursion() {
        let gestures = GestureHost()
        let graph = gestures.graph
        let parentA = graph.makeSubgraph()
        let parentB = graph.makeSubgraph()
        var wrappers: [Subgraph] = []
        wrappers.reserveCapacity(2000)
        for _ in 0..<20_000 {
            let wrapper = graph.makeSubgraph()
            graph.addChild(wrapper, to: parentA)
            graph.addChild(wrapper, to: parentB)
            wrappers.append(wrapper)
        }
        #expect(wrappers.allSatisfy { graph.isValid($0) })

        graph.invalidate(parentB)
        #expect(wrappers.allSatisfy { graph.isValid($0) == false })
    }
}
