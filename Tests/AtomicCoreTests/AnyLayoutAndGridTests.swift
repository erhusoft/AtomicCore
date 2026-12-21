import Testing
import AtomicGraph
@_spi(Host) import AtomicCore

@Suite("AnyLayoutAndGridTests")
@MainActor
struct AnyLayoutAndGridTests {

    struct DummyLayout: Layout {
        func sizeThatFits(proposal: ProposedLayoutSize, subviews: LayoutSubviews, cache: inout Void) -> LayoutSize {
            LayoutSize(width: 80, height: 40)
        }
        func placeSubviews(in bounds: LayoutRect, proposal: ProposedLayoutSize, subviews: LayoutSubviews, cache: inout Void) {}
    }

    @MainActor
    @Test func anyLayoutEvaluationInGraph() {
        let erased = AnyLayout(DummyLayout())
        let container = erased {
            Text("Erased Content")
        }

        let graph = Graph()
        defer { withExtendedLifetime(graph) {} }
        let root = graph.rootSubgraph

        root.apply {
            let host = GraphHost(sharedGraph: graph)
            let inputs = ViewInputs(base: GraphInputs(host: host), owner: root)
            let outputs = type(of: container)._makeView(
                view: _GraphValue(value: Attribute(value: container)),
                inputs: inputs
            )

            let comp = outputs[LayoutOutputKey.self]
            #expect(comp != nil)
            if let c = comp {
                let size = c.value.engine.size(ProposedLayoutSize(width: 100, height: 100))
                #expect(size.width == 80)
                #expect(size.height == 40)
            }
        }
    }

    @MainActor
    @Test func lazyVGridAndHGridEvaluation() {
        let cols = [GridItem(.fixed(50)), GridItem(.flexible())]
        let vgrid = LazyVGrid(columns: cols, spacing: 10) {
            Text("Item A")
            Text("Item B")
        }

        let rows = [GridItem(.fixed(30))]
        let hgrid = LazyHGrid(rows: rows, spacing: 5) {
            Text("Item 1")
            Text("Item 2")
        }

        let graph = Graph()
        defer { withExtendedLifetime(graph) {} }
        let root = graph.rootSubgraph

        root.apply {
            let host = GraphHost(sharedGraph: graph)
            let inputs = ViewInputs(base: GraphInputs(host: host), owner: root)

            let vOutputs = type(of: vgrid)._makeView(
                view: _GraphValue(value: Attribute(value: vgrid)),
                inputs: inputs
            )
            #expect(vOutputs[LayoutOutputKey.self] != nil)

            let hOutputs = type(of: hgrid)._makeView(
                view: _GraphValue(value: Attribute(value: hgrid)),
                inputs: inputs
            )
            #expect(hOutputs[LayoutOutputKey.self] != nil)
        }
    }
}
