import Testing
import SwiftAttributeGraph
@_spi(Host) import SAGCore

@Suite("LayoutGraphConnectionTests")
struct LayoutGraphConnectionTests {

    @Test func vStackProducesLayoutComputerAttributeInGraph() {
        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)

        var capturedOutputs: ViewOutputs?
        host.onInstantiateOutputs = { h in
            let stack = VStack(spacing: 12) {
                Text("Inside Stack")
            }
            capturedOutputs = h.makeRootView(stack) { value, inputs in
                VStack<Text>._makeView(view: value, inputs: inputs)
            }
        }
        host.instantiateIfNeeded()

        #expect(capturedOutputs != nil)
        let layoutAttr = capturedOutputs?[LayoutOutputKey.self]
        #expect(layoutAttr != nil)

        if let attr = layoutAttr {
            let computer = graph.value(of: attr)
            #expect(computer.generation == 1)
            let measured = SizeThatFitsMeasurer.measure(
                root: attr,
                in: graph,
                proposal: ProposedLayoutSize(width: 200, height: 100)
            )
            #expect(measured.width >= 0)
            #expect(measured.height >= 0)
        }
    }

    @Test func hStackProducesLayoutComputerAttributeInGraph() {
        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)

        var capturedOutputs: ViewOutputs?
        host.onInstantiateOutputs = { h in
            let stack = HStack(spacing: 8) {
                Text("Item")
            }
            capturedOutputs = h.makeRootView(stack) { value, inputs in
                HStack<Text>._makeView(view: value, inputs: inputs)
            }
        }
        host.instantiateIfNeeded()

        #expect(capturedOutputs != nil)
        let layoutAttr = capturedOutputs?[LayoutOutputKey.self]
        #expect(layoutAttr != nil)

        if let attr = layoutAttr {
            let computer = graph.value(of: attr)
            #expect(computer.generation == 1)
            let measured = SizeThatFitsMeasurer.measure(
                root: attr,
                in: graph,
                proposal: ProposedLayoutSize(width: 300, height: 100)
            )
            #expect(measured.width >= 0)
        }
    }

    @Test func frameModifierProducesLayoutComputerAttributeInGraph() {
        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)

        var capturedOutputs: ViewOutputs?
        host.onInstantiateOutputs = { h in
            let view = Text("Fixed").frame(width: 120, height: 60)
            capturedOutputs = h.makeRootView(view) { val, inputs in
                ModifiedContent<Text, _FrameLayout>._makeView(view: val, inputs: inputs)
            }
        }
        host.instantiateIfNeeded()

        #expect(capturedOutputs != nil)
        let layoutAttr = capturedOutputs?[LayoutOutputKey.self]
        #expect(layoutAttr != nil)

        if let attr = layoutAttr {
            let measured = SizeThatFitsMeasurer.measure(
                root: attr,
                in: graph,
                proposal: ProposedLayoutSize(width: 500, height: 500)
            )
            #expect(measured.width == 120)
            #expect(measured.height == 60)
        }
    }

    @Test func paddingModifierProducesLayoutComputerAttributeInGraph() {
        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)

        var capturedOutputs: ViewOutputs?
        host.onInstantiateOutputs = { h in
            let view = Text("Pad").padding(10)
            capturedOutputs = h.makeRootView(view) { val, inputs in
                ModifiedContent<Text, _PaddingLayout>._makeView(view: val, inputs: inputs)
            }
        }
        host.instantiateIfNeeded()

        #expect(capturedOutputs != nil)
        let layoutAttr = capturedOutputs?[LayoutOutputKey.self]
        #expect(layoutAttr != nil)

        if let attr = layoutAttr {
            let measured = SizeThatFitsMeasurer.measure(
                root: attr,
                in: graph,
                proposal: ProposedLayoutSize(width: 100, height: 50)
            )
            // 10 padding on left/right = +20, top/bottom = +20
            #expect(measured.width >= 20)
            #expect(measured.height >= 20)
        }
    }
}
