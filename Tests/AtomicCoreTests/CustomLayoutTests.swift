import Testing
import AtomicGraph
@_spi(Host) import AtomicCore

@Suite("CustomLayoutTests")
@MainActor
struct CustomLayoutTests {

    struct SimpleRowLayout: Layout {
        let padding: Double

        func sizeThatFits(
            proposal: ProposedLayoutSize,
            subviews: LayoutSubviews,
            cache: inout Void
        ) -> LayoutSize {
            guard let first = subviews.first else {
                return LayoutSize(width: 0, height: 0)
            }
            let childSize = first.sizeThatFits(proposal)
            return LayoutSize(width: childSize.width + padding * 2, height: childSize.height + padding * 2)
        }

        func placeSubviews(
            in bounds: LayoutRect,
            proposal: ProposedLayoutSize,
            subviews: LayoutSubviews,
            cache: inout Void
        ) {
            for subview in subviews {
                subview.place(at: bounds.origin, proposal: proposal)
            }
        }
    }

    @MainActor
    @Test func customLayoutEvaluationInGraph() {
        let customLayout = SimpleRowLayout(padding: 10)
        let container = customLayout {
            Text("Custom Layout Content")
        }

        let graph = Graph()
        let root = graph.rootSubgraph

        root.apply {
            let host = GraphHost(sharedGraph: graph)
            let inputs = ViewInputs(base: GraphInputs(host: host), owner: root)
            let outputs = type(of: container)._makeView(
                view: _GraphValue(value: Attribute(value: container)),
                inputs: inputs
            )

            let computerAttr = outputs[LayoutOutputKey.self]
            #expect(computerAttr != nil)

            if let comp = computerAttr {
                let size = comp.value.engine.size(ProposedLayoutSize(width: 100, height: nil))
                #expect(size.width >= 20)
                #expect(size.height >= 20)
            }
        }
    }
}
