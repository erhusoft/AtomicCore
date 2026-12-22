import Testing
@_spi(Host) @testable import AtomicCore
import AtomicGraph

@Suite("ShapesAndDrawingTests")
@MainActor
struct ShapesAndDrawingTests {
    @Test
    func affineShapeTransformMapsEndpointsAndBezierControls() {
        var path = Path()
        path.move(to: CGPoint(x: 1, y: 2))
        path.addQuadCurve(to: CGPoint(x: 3, y: 4), control: CGPoint(x: 5, y: 6))
        path.addCurve(to: CGPoint(x: 7, y: 8), control1: CGPoint(x: 9, y: 10), control2: CGPoint(x: 11, y: 12))
        path.closeSubpath()

        let transform = CGAffineTransform(a: 0, b: 2, c: -3, d: 0, tx: 10, ty: 20)
        let result = path.transform(transform).path(in: .zero)
        #expect(result.elements == [
            .move(to: LayoutPoint(x: 4, y: 22)),
            .quadCurve(to: LayoutPoint(x: -2, y: 26), control: LayoutPoint(x: -8, y: 30)),
            .curve(to: LayoutPoint(x: -14, y: 34),
                   control1: LayoutPoint(x: -20, y: 38), control2: LayoutPoint(x: -26, y: 42)),
            .closeSubpath
        ])
    }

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

        // A move, four sides, four corners of three curves and the close.
        #expect(path.elements.count == 18)
        #expect(path.elements.filter { if case .curve = $0 { true } else { false } }.count == 12)
        #expect(path.elements.last == .closeSubpath)

        let circular = RoundedRectangle(cornerRadius: 10, style: .circular).path(in: rect)
        #expect(circular.elements.count == 10)
        #expect(circular.elements.filter { if case .curve = $0 { true } else { false } }.count == 4)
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
        // A shape alone is drawn with the foreground style.
        #expect(capturedOutputs?.all.isEmpty == false)
    }
}
