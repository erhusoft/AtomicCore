import Testing
import SwiftAttributeGraph
@_spi(Host) import SAGCore

@Suite("LazyStackTests")
struct LazyStackTests {

    @MainActor
    @Test func lazyVStackLayoutEvaluationInGraph() {
        let vstack = LazyVStack(alignment: .leading, spacing: 12) {
            Text("Lazy Header")
            Text("Lazy Item 1")
            Text("Lazy Item 2")
        }

        let graph = Graph()
        let root = graph.rootSubgraph

        graph.withCurrent(root) {
            let host = GraphHost(sharedGraph: graph)
            let inputs = ViewInputs(base: GraphInputs(host: host), owner: root)
            let outputs = type(of: vstack)._makeView(
                view: _GraphValue(value: graph.makeInput(vstack)),
                inputs: inputs
            )

            let computerAttr = outputs[LayoutOutputKey.self]
            #expect(computerAttr != nil)

            if let comp = computerAttr {
                let size = graph.value(of: comp).engine.size(ProposedLayoutSize(width: 300, height: nil))
                #expect(size.width >= 0)
                #expect(size.height >= 0)
            }
        }
    }

    @MainActor
    @Test func lazyHStackLayoutEvaluationInGraph() {
        let hstack = LazyHStack(alignment: .center, spacing: 6) {
            Text("Left")
            Text("Center")
            Text("Right")
        }

        let graph = Graph()
        let root = graph.rootSubgraph

        graph.withCurrent(root) {
            let host = GraphHost(sharedGraph: graph)
            let inputs = ViewInputs(base: GraphInputs(host: host), owner: root)
            let outputs = type(of: hstack)._makeView(
                view: _GraphValue(value: graph.makeInput(hstack)),
                inputs: inputs
            )

            let computerAttr = outputs[LayoutOutputKey.self]
            #expect(computerAttr != nil)

            if let comp = computerAttr {
                let size = graph.value(of: comp).engine.size(ProposedLayoutSize(width: nil, height: 40))
                #expect(size.width >= 0)
                #expect(size.height >= 0)
            }
        }
    }
}
