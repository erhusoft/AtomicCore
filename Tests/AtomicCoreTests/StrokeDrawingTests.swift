import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private func draw<V: View>(_ view: V) -> [DisplayListItem] {
    let host = GraphHost(sharedGraph: Graph())
    var outputs: ViewOutputs?
    host.onInstantiateOutputs = { h in
        outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
    }
    host.instantiateIfNeeded()
    host.render(at: Time(seconds: 0)) { _ in }
    return withExtendedLifetime(host) { outputs?[DisplayListOutputKey.self]?.value.items ?? [] }
}

@Suite(.serialized) @MainActor
 struct StrokeDrawingTests {
    private let color = Color(red: 0.5, green: 0.25, blue: 0.75)

    @Test func aStrokedShapeIsAnOutline() {
        let rect = draw(Rectangle().stroke(color, lineWidth: 2).frame(width: 40, height: 20))
        #expect(rect.first?.content == .strokeRect(
            colorRed: 0.5, colorGreen: 0.25, colorBlue: 0.75, colorAlpha: 1, lineWidth: 2))
        let rounded = draw(RoundedRectangle(cornerRadius: 6).stroke(color).frame(width: 40, height: 20))
        #expect(rounded.first?.content == .strokeRoundedRect(
            cornerRadius: 6, colorRed: 0.5, colorGreen: 0.25, colorBlue: 0.75, colorAlpha: 1, lineWidth: 1))
        let circle = draw(Circle().stroke(color, lineWidth: 3).frame(width: 40, height: 40))
        #expect(circle.first?.content == .strokeEllipse(
            colorRed: 0.5, colorGreen: 0.25, colorBlue: 0.75, colorAlpha: 1, lineWidth: 3))
    }

    @Test func aStrokeBorderStaysInsideItsRegion() {
        let items = draw(Rectangle().strokeBorder(color, lineWidth: 4).frame(width: 40, height: 20))
        #expect(items.first?.frame == LayoutPoint(x: 2, y: 2))
        #expect(items.first?.size == LayoutSize(width: 36, height: 16))
    }
}
