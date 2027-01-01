import Testing
import Observation
import AtomicGraph
@_spi(Host) @testable import AtomicCore

@available(macOS 14, *)
@Observable private final class Place: @unchecked Sendable {
    var x = 10.0
    var opacity = 1.0
}

/// A canvas keeps what its texts work out from one pass to the next, and they are drawn as they would be anew.
@Suite(.serialized) @MainActor
struct CanvasKeptTextTests {
    private struct Drawn: Equatable {
        let string: String
        let frame: LayoutPoint
        let size: LayoutSize
        let red: Double
        let alpha: Double
    }

    /// A host that draws `view`, with what it drew after each change.
    private final class Drawing {
        let host = GraphHost(sharedGraph: Graph())
        var outputs: ViewOutputs?
        private var frame = 0.0

        init<V: View>(_ view: V) {
            host.onInstantiateOutputs = { [unowned self] h in
                outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
            }
            host.instantiateIfNeeded()
        }

        func texts() -> [Drawn] {
            host.render(at: Time(seconds: frame)) { _ in }
            frame += 1
            return (outputs?[DisplayListOutputKey.self]?.value.items ?? []).withPicturesOpened.compactMap { item in
                guard case let .text(string, _, _, _, _, red, _, _, alpha)? = item.content else { return nil }
                return Drawn(string: string, frame: item.frame, size: item.size, red: red, alpha: alpha)
            }
        }
    }

    @available(macOS 14, *)
    @Test func aTextDrawnAgainElsewhereIsMovedAsItWas() throws {
        let place = Place()
        let drawing = Drawing(Canvas { context, _ in
            context.draw(Text("Node"), at: LayoutPoint(x: place.x, y: 20), anchor: .topLeading)
            context.draw(Text("Node").font(.system(size: 30)), at: LayoutPoint(x: place.x, y: 40), anchor: .topLeading)
        }.frame(width: 200, height: 100))
        let first = drawing.texts()
        try #require(first.count == 2)
        place.x = 30
        let moved = drawing.texts()
        try #require(moved.count == 2)
        for (before, after) in zip(first, moved) {
            #expect(after.frame == LayoutPoint(x: 30, y: before.frame.y))
            #expect(after.size == before.size && after.string == before.string && after.red == before.red)
        }
        // The larger one is another text, measured on its own.
        #expect(moved[0].size != moved[1].size)
    }

    @available(macOS 14, *)
    @Test func aKeptTextFollowsTheColorsAroundOnceTheyChange() throws {
        let place = Place()
        let drawing = Drawing(Canvas { context, _ in
            context.draw(Text("Node"), at: LayoutPoint(x: place.x, y: 20))
        }.frame(width: 200, height: 100))
        #expect(drawing.texts().first?.red == 0)
        place.x = 30
        #expect(drawing.texts().first?.red == 0)
        drawing.host.data.environment.value.foregroundStyle = AnyShapeStyle(Color(red: 1, green: 0, blue: 0))
        let red = try #require(drawing.texts().first)
        #expect(red.red == 1 && red.frame.x < 30)
        place.x = 50
        #expect(drawing.texts().first?.red == 1)
    }

    @available(macOS 14, *)
    @Test func aKeptTextTakesTheOpacityOfThePass() throws {
        let place = Place()
        let drawing = Drawing(Canvas { context, _ in
            context.opacity = place.opacity
            context.draw(Text("Node"), at: LayoutPoint(x: 20, y: 20))
        }.frame(width: 200, height: 100))
        let whole = try #require(drawing.texts().first?.alpha)
        place.opacity = 0.5
        #expect(drawing.texts().first?.alpha == whole * 0.5)
        place.opacity = 1
        #expect(drawing.texts().first?.alpha == whole)
    }

    @available(macOS 14, *)
    @Test func aTextTurnedOrScaledIsStillPlacedThroughTheTransform() throws {
        let place = Place()
        let drawing = Drawing(Canvas { context, _ in
            context.scaleBy(x: 2, y: 2)
            context.draw(Text("Node"), at: LayoutPoint(x: place.x, y: 20), anchor: .topLeading)
        }.frame(width: 200, height: 100))
        let first = try #require(drawing.texts().first)
        place.x = 30
        let moved = try #require(drawing.texts().first)
        #expect(moved.frame == LayoutPoint(x: 30, y: 20) && moved.size == first.size)
    }
}
