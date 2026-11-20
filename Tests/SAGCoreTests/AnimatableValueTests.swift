import Testing
@_spi(Host) import SAGCore
import SwiftAttributeGraph

@Suite("AnimatableValueTests")
struct AnimatableValueTests {
    /// C9 step 1 (DISENO-C9-ANIMACION D4): without animation the value jumps to its target in the same cycle and keeps
    /// no intermediate state.
    @Test
    func step1WithoutAnimationTheValueJumpsInTheSameCycle() {
        let graph = Graph()
        let source = graph.makeInput(1.0)
        let animated = graph.makeStatefulRule(AnimatableValueRule(source: source))

        #expect(graph.value(of: animated) == 1.0)

        graph.setValue(5.0, for: source)
        #expect(graph.value(of: animated) == 5.0)

        graph.setValue(2.0, for: source)
        #expect(graph.value(of: animated) == 2.0)
    }
}
