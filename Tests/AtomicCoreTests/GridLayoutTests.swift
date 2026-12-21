import Testing
import AtomicGraph
@_spi(Host) import AtomicCore

@Suite("GridLayoutTests")
@MainActor
struct GridLayoutTests {

    @MainActor
    @Test func gridAndGridRowLayoutEvaluationInGraph() {
        let grid = Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 10) {
            GridRow {
                Text("Cell 1")
                Text("Cell 2")
            }
            GridRow {
                Text("Cell 3")
                Text("Cell 4")
            }
        }

        let graph = Graph()
        let root = graph.rootSubgraph

        root.apply {
            let host = GraphHost(sharedGraph: graph)
            let inputs = ViewInputs(base: GraphInputs(host: host), owner: root)
            let outputs = type(of: grid)._makeView(
                view: _GraphValue(value: Attribute(value: grid)),
                inputs: inputs
            )

            let computerAttr = outputs[LayoutOutputKey.self]
            #expect(computerAttr != nil)

            if let comp = computerAttr {
                let size = comp.value.engine.size(ProposedLayoutSize(width: 200, height: 100))
                #expect(size.width >= 0)
                #expect(size.height >= 0)
            }
        }
    }
}
