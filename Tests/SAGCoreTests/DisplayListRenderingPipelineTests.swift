import Testing
import SwiftAttributeGraph
@_spi(Host) import SAGCore

@Suite("DisplayListRenderingPipelineTests")
struct DisplayListRenderingPipelineTests {

    @Test func textProducesDisplayListOutputInGraph() {
        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)

        var capturedOutputs: ViewOutputs?
        host.onInstantiateOutputs = { h in
            let text = Text("Render Me")
            capturedOutputs = h.makeRootView(text) { val, inputs in
                Text._makeView(view: val, inputs: inputs)
            }
        }
        host.instantiateIfNeeded()

        #expect(capturedOutputs != nil)
        let displayListAttr = capturedOutputs?[DisplayListOutputKey.self]
        #expect(displayListAttr != nil)

        if let attr = displayListAttr {
            let list = graph.value(of: attr)
            #expect(list.items.count == 1)
            #expect(list.items[0].payload == 1)
            #expect(list.items[0].size.width == 9.0 * 8.0) // 9 chars * 8pt
        }
    }

    @Test func headlessRendererEvaluatesDisplayListAtTime() {
        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)
        let renderer = HeadlessViewRenderer(host: host)

        var capturedList: DisplayList?
        host.onInstantiateOutputs = { h in
            let img = Image(systemName: "star")
            let outputs = h.makeRootView(img) { val, inputs in
                Image._makeView(view: val, inputs: inputs)
            }
            if let attr = outputs[DisplayListOutputKey.self] {
                capturedList = graph.value(of: attr)
            }
        }
        host.instantiateIfNeeded()

        let renderResult = renderer.render(at: Time(seconds: 0.1)) { h in
            capturedList
        }

        #expect(renderResult != nil)
        #expect(renderResult?.items.count == 1)
        #expect(renderResult?.items[0].payload == 2)
        #expect(renderResult?.items[0].size == LayoutSize(width: 24, height: 24))
    }
}
