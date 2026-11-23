import Testing
import SwiftAttributeGraph
@_spi(Host) import SAGCore

@Suite("GradientTests")
struct GradientTests {

    @MainActor
    @Test func gradientStopInterpolation() {
        let grad = Gradient(colors: [.red, .blue])
        #expect(grad.stops.count == 2)
        #expect(grad.stops[0].location == 0.0)
        #expect(grad.stops[1].location == 1.0)

        let tripleGrad = Gradient(colors: [.red, .green, .blue])
        #expect(tripleGrad.stops.count == 3)
        #expect(tripleGrad.stops[1].location == 0.5)
    }

    @MainActor
    @Test func linearGradientEvaluationInGraph() {
        let linear = LinearGradient(
            colors: [.red, .blue],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )

        let graph = Graph()
        let root = graph.rootSubgraph

        graph.withCurrent(root) {
            let host = GraphHost(sharedGraph: graph)
            let inputs = ViewInputs(base: GraphInputs(host: host), owner: root)
            let outputs = LinearGradient._makeView(
                view: _GraphValue(value: graph.makeInput(linear)),
                inputs: inputs
            )

            let computerAttr = outputs[LayoutOutputKey.self]
            #expect(computerAttr != nil)

            if let comp = computerAttr {
                let size = graph.value(of: comp).engine.size(ProposedLayoutSize(width: 100, height: 50))
                #expect(size.width == 100)
                #expect(size.height == 50)
            }
        }
    }

    @MainActor
    @Test func radialAndAngularGradientsEvaluation() {
        let radial = RadialGradient(
            colors: [.black, .white],
            center: .center,
            startRadius: 5,
            endRadius: 50
        )
        let angular = AngularGradient(
            colors: [.red, .yellow, .red],
            center: .center
        )

        let graph = Graph()
        let root = graph.rootSubgraph

        graph.withCurrent(root) {
            let host = GraphHost(sharedGraph: graph)
            let inputs = ViewInputs(base: GraphInputs(host: host), owner: root)

            let radOutputs = RadialGradient._makeView(
                view: _GraphValue(value: graph.makeInput(radial)),
                inputs: inputs
            )
            #expect(radOutputs[LayoutOutputKey.self] != nil)

            let angOutputs = AngularGradient._makeView(
                view: _GraphValue(value: graph.makeInput(angular)),
                inputs: inputs
            )
            #expect(angOutputs[LayoutOutputKey.self] != nil)
        }
    }
}
