import Testing
import AtomicRender
import AtomicGraph
@_spi(Host) @testable import AtomicCore

/// Views are drawn on whole pixels: each edge of what a view draws goes to the nearest pixel of the window, and a text
/// takes whole pixels, so that it is never drawn across one.
@Suite(.serialized)
@MainActor
struct PixelSnappingTests {
    private func list<V: View>(_ view: V, scale: Double = 1) throws -> DisplayList {
        let host = GraphHost(sharedGraph: Graph())
        host.data.environment.value.displayScale = scale
        var outputs: ViewOutputs?
        host.onInstantiateOutputs = { h in
            outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        let rendered = host.render(at: Time(seconds: 0)) { _ in outputs?[DisplayListOutputKey.self]?.value }
        return try #require(rendered)
    }

    private func fills(_ list: RenderDisplayList) -> [RenderRect] {
        list.commands.compactMap { command in
            guard case let .fill(path, _, _) = command else { return nil }
            let xs = path.elements.compactMap { if case let .move(p) = $0 { p.x } else if case let .line(p) = $0 { p.x } else { nil } }
            let ys = path.elements.compactMap { if case let .move(p) = $0 { p.y } else if case let .line(p) = $0 { p.y } else { nil } }
            guard let x0 = xs.min(), let x1 = xs.max(), let y0 = ys.min(), let y1 = ys.max() else { return nil }
            return RenderRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
        }
    }

    @Test func eachEdgeGoesToTheNearestPixel() throws {
        let scene = try list(Color.red.frame(width: 10.7, height: 10.3).padding(.leading, 10.5)
            .frame(width: 100, height: 40, alignment: .topLeading))
        #expect(fills(try scene.renderDisplayList()) == [RenderRect(x: 10.5, y: 0, width: 10.7, height: 10.3)])
        // 10.5 rounds up to 11, 21.2 down to 21; 10.3 to 10.
        #expect(fills(try scene.renderDisplayList(pixelScale: 1)) == [RenderRect(x: 11, y: 0, width: 10, height: 10)])
        // At twice the scale, half points are pixels.
        #expect(fills(try scene.renderDisplayList(pixelScale: 2)) == [RenderRect(x: 10.5, y: 0, width: 10.5, height: 10.5)])
    }

    @Test func aTextTakesWholePixels() throws {
        // The default measurer makes each character half as wide as the font size: 3 × 6.5 = 19.5.
        func textWidth(scale: Double) throws -> Double {
            let scene = try list(Text("abc").font(.system(size: 13)).background(Color.red), scale: scale)
            let text = try #require(scene.items.first { if case .text? = $0.content { true } else { false } })
            let fill = try #require(scene.items.first { if case .fillRect? = $0.content { true } else { false } })
            #expect(fill.size.width == text.size.width)
            return text.size.width
        }
        #expect(try textWidth(scale: 1) == 20)
        #expect(try textWidth(scale: 2) == 19.5)
    }
}
