import Testing
@_spi(Host) @testable import AtomicCore
import AtomicGraph

@Suite("ShapesAndDrawingTests")
struct ShapesAndDrawingTests {
    @Test
    func pathAndRectangleGeometry() {
        let rect = LayoutRect(x: 10, y: 20, width: 100, height: 200)
        let shape = Rectangle()
        let path = shape.path(in: rect)

        #expect(path.elements.count == 5)
        #expect(path.elements[0] == .move(to: LayoutPoint(x: 10, y: 20)))
        #expect(path.elements[1] == .line(to: LayoutPoint(x: 110, y: 20)))
        #expect(path.elements[2] == .line(to: LayoutPoint(x: 110, y: 220)))
        #expect(path.elements[3] == .line(to: LayoutPoint(x: 10, y: 220)))
        #expect(path.elements[4] == .closeSubpath)

        let fittedSize = shape.sizeThatFits(ProposedLayoutSize(width: 50, height: 50))
        #expect(fittedSize.width == 50)
        #expect(fittedSize.height == 50)
    }

    @Test
    func circleAndEllipseGeometry() {
        let rect = LayoutRect(x: 0, y: 0, width: 100, height: 50)
        let circle = Circle()
        let circlePath = circle.path(in: rect)
        #expect(circlePath.elements.count == 6)

        let ellipse = Ellipse()
        let ellipsePath = ellipse.path(in: rect)
        #expect(ellipsePath.elements.count == 6)
    }

    @Test
    func roundedRectangleGeometry() {
        let rect = LayoutRect(x: 0, y: 0, width: 100, height: 100)
        let rounded = RoundedRectangle(cornerRadius: 10)
        let path = rounded.path(in: rect)

        // A move, four sides, four curved corners and the close.
        #expect(path.elements.count == 10)
        #expect(path.elements.filter { if case .curve = $0 { true } else { false } }.count == 4)
        #expect(path.elements.last == .closeSubpath)
    }

    @Test
    func colorCreationAndEquality() {
        let c1 = Color(red: 1, green: 0, blue: 0)
        let c2 = Color.red
        #expect(c1.red == c2.red)
        #expect(c1.opacity == 1.0)

        let clear = Color.clear
        #expect(clear.opacity == 0.0)

        let white = Color(white: 1.0)
        #expect(white.red == 1.0 && white.green == 1.0 && white.blue == 1.0)
    }

    @Test
    func shapesConformToViewAndGenerateOutputs() {
        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)

        var capturedOutputs: ViewOutputs?
        host.onInstantiateOutputs = { h in
            capturedOutputs = h.makeRootView(Rectangle()) { value, inputs in
                Rectangle._makeView(view: value, inputs: inputs)
            }
        }
        host.instantiateIfNeeded()
        #expect(capturedOutputs != nil)
        #expect(capturedOutputs?.all.isEmpty == true)
    }
}
