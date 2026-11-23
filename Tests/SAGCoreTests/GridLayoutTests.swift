import Testing
import SwiftAttributeGraph
@_spi(Host) import SAGCore

@Suite("GridLayoutTests")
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

        graph.withCurrent(root) {
            let host = GraphHost(sharedGraph: graph)
            let inputs = ViewInputs(base: GraphInputs(host: host), owner: root)
            let outputs = type(of: grid)._makeView(
                view: _GraphValue(value: graph.makeInput(grid)),
                inputs: inputs
            )

            let computerAttr = outputs[LayoutOutputKey.self]
            #expect(computerAttr != nil)

            if let comp = computerAttr {
                let size = graph.value(of: comp).engine.size(ProposedLayoutSize(width: 200, height: 100))
                #expect(size.width >= 0)
                #expect(size.height >= 0)
            }
        }
    }
}
