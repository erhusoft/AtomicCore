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
}
