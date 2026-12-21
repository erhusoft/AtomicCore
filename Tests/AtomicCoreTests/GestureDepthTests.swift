import Testing
@_spi(Host) import AtomicCore
import AtomicGraph

@Suite("GestureDepthTests")
@MainActor
struct GestureDepthTests {
    /// C11 step 6 (DISENO-C11 §5.6): many wrappers under one gesture host, without recursion. The wrappers are flat
    /// siblings with a secondary parent, which measures breadth, not depth.
    @Test
    func step6ManyWrappersAreCreatedAndInvalidatedWithoutRecursion() {
        let gestures = GestureHost()
        let graph = gestures.graph
        let parentA = Subgraph(graph: graph)
        let parentB = Subgraph(graph: graph)
        var wrappers: [Subgraph] = []
        wrappers.reserveCapacity(2000)
        for _ in 0..<20_000 {
            let wrapper = Subgraph(graph: graph)
            parentA.addChild(wrapper)
            parentB.addChild(wrapper)
            wrappers.append(wrapper)
        }
        #expect(wrappers.allSatisfy { ($0).isValid })

        parentB.invalidate()
        #expect(wrappers.allSatisfy { ($0).isValid == false })
    }
}
