import Testing
import AtomicGraph
import struct AtomicGraphics.CGAffineTransform
@_spi(Host) @testable import AtomicCore

private func draw<V: View>(_ view: V) -> [DisplayListItem] {
    let host = GraphHost(sharedGraph: Graph())
    var outputs: ViewOutputs?
    host.onInstantiateOutputs = { h in
        outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
    }
    host.instantiateIfNeeded()
    host.render(at: Time(seconds: 0)) { _ in }
    return withExtendedLifetime(host) { (outputs?[DisplayListOutputKey.self]?.value.items ?? []).withPicturesOpened }
}

private func pathColor(_ item: DisplayListItem?) -> (Double, Double, Double, Double, Bool, Double)? {
    guard case let .path(_, r, g, b, a, isStroke, width, _)? = item?.content else { return nil }
    return (r, g, b, a, isStroke, width)
}

@Suite(.serialized) @MainActor
 struct CanvasDrawingTests {
    @Test func aFilledPathBecomesAnItemAtItsPlace() {
        let items = draw(Canvas { context, _ in
            context.fill(Path(LayoutRect(x: 10, y: 5, width: 20, height: 8)), with: .color(.red))
        }.frame(width: 80, height: 40))
        #expect(items.count == 1)
        #expect(items.first?.frame == LayoutPoint(x: 10, y: 5))
        #expect(items.first?.size == LayoutSize(width: 20, height: 8))
        let paint = pathColor(items.first)
        #expect(paint?.0 == Color.red.red && paint?.3 == 1 && paint?.4 == false)
    }

    @Test func theRendererGetsTheCanvasSize() {
        let items = draw(Canvas { context, size in
            context.fill(Path(LayoutRect(origin: .zero, size: size)), with: .color(.blue))
        }.frame(width: 80, height: 40))
        #expect(items.first?.size == LayoutSize(width: 80, height: 40))
    }

    @Test func aStrokeKeepsItsLineWidth() {
        let items = draw(Canvas { context, _ in
            var line = Path()
            line.move(to: LayoutPoint(x: 0, y: 0))
            line.addLine(to: LayoutPoint(x: 30, y: 10))
            context.stroke(line, with: .color(.green), lineWidth: 3)
        }.frame(width: 80, height: 40))
        let paint = pathColor(items.first)
        #expect(paint?.4 == true && paint?.5 == 3)
    }

    @Test func translationAndOpacityApplyToLaterDrawing() {
        let items = draw(Canvas { context, _ in
            context.translateBy(x: 5, y: 7)
            context.opacity = 0.5
            context.fill(Path(LayoutRect(x: 0, y: 0, width: 10, height: 10)), with: .color(.red))
        }.frame(width: 80, height: 40))
        #expect(items.first?.frame == LayoutPoint(x: 5, y: 7))
        #expect(pathColor(items.first)?.3 == 0.5)
    }

    @Test func scalingGrowsThePath() {
        let items = draw(Canvas { context, _ in
            context.scaleBy(x: 2, y: 3)
            context.fill(Path(LayoutRect(x: 1, y: 1, width: 10, height: 10)), with: .color(.red))
        }.frame(width: 80, height: 40))
        #expect(items.first?.frame == LayoutPoint(x: 2, y: 3))
        #expect(items.first?.size == LayoutSize(width: 20, height: 30))
    }

    @Test func portableAndPlatformTransformsComposeBeforeDrawing() {
        let items = draw(Canvas { context, _ in
            context.transform = .init(translationX: 40, y: 20)
            context.concatenate(graphicsTransform: .init(a: 0, b: 1, c: -1, d: 0, tx: 0, ty: 0))
            context.scaleBy(x: 2, y: 3)
            context.concatenate(.init(translationX: 1, y: 2))

            #expect(context.transform == .init(a: 0, b: 2, c: -3, d: 0, tx: 34, ty: 22))

            var path = Path()
            path.move(to: LayoutPoint(x: 0, y: 0))
            path.addQuadCurve(to: LayoutPoint(x: 2, y: 3), control: LayoutPoint(x: 1, y: 4))
            context.fill(path, with: .color(.red))
        }.frame(width: 80, height: 40))

        guard case let .path(_, _, _, _, _, _, _, elements)? = items.first?.content else {
            Issue.record("Expected a transformed path")
            return
        }
        #expect(elements == [
            .move(to: LayoutPoint(x: 34, y: 22)),
            .quadCurve(to: LayoutPoint(x: 25, y: 26), control: LayoutPoint(x: 22, y: 24))
        ])
    }

    @Test func textIsPlacedByItsAnchor() {
        let items = draw(Canvas { context, _ in
            context.draw(Text("Hola"), at: LayoutPoint(x: 12, y: 4), anchor: .topLeading)
        }.frame(width: 80, height: 40))
        guard case let .text(string, _, _, _, _, _, _, _, _)? = items.first?.content else {
            Issue.record("no text item"); return
        }
        #expect(string == "Hola")
        #expect(items.first?.frame == LayoutPoint(x: 12, y: 4))
        let centered = draw(Canvas { context, _ in
            context.draw(Text("Hola"), at: LayoutPoint(x: 40, y: 20))
        }.frame(width: 80, height: 40))
        let size = centered.first?.size ?? .zero
        #expect(centered.first?.frame == LayoutPoint(x: 40 - size.width / 2, y: 20 - size.height / 2))
    }

    @Test func theOldShapeStyleCallsStillDraw() {
        let items = draw(Canvas { context, _ in
            context.fill(Path(LayoutRect(x: 0, y: 0, width: 4, height: 4)), with: AnyShapeStyle(Color.red))
        }.frame(width: 80, height: 40))
        #expect(items.count == 1)
    }
}
