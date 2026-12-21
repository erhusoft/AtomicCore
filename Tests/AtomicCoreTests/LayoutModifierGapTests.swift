import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private func draw<V: View>(_ view: V) -> DisplayList {
    let host = GraphHost(sharedGraph: Graph())
    var outputs: ViewOutputs?
    host.onInstantiateOutputs = { h in
        outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
    }
    host.instantiateIfNeeded()
    host.render(at: Time(seconds: 0)) { _ in }
    return withExtendedLifetime(host) { outputs?[DisplayListOutputKey.self]?.value ?? DisplayList(items: []) }
}

private func textItem(_ list: DisplayList) -> DisplayListItem? {
    list.items.first { if case .text? = $0.content { true } else { false } }
}

@Suite(.serialized) @MainActor
 struct LayoutModifierGapTests {
    @Test func fixedSizeKeepsTheIdealSizeInsteadOfTheProposal() throws {
        let text = "una frase bastante larga"
        let wrapped = try #require(textItem(draw(Text(text).frame(width: 30))))
        let fixed = try #require(textItem(draw(Text(text).fixedSize().frame(width: 30))))
        #expect(wrapped.size.width <= 30)
        #expect(fixed.size.width > 30)
        #expect(fixed.size.height < wrapped.size.height)
    }

    @Test func fixedSizeOnOneAxisLeavesTheOtherAxisProposed() throws {
        let fixed = try #require(textItem(draw(
            Text("una frase bastante larga").fixedSize(horizontal: false, vertical: true).frame(width: 30))))
        #expect(fixed.size.width <= 30)
    }

    @Test func positionCentersTheViewOnThePointAndFillsTheProposal() throws {
        let list = draw(Color.red.frame(width: 10, height: 10).position(x: 50, y: 40).frame(width: 200, height: 100))
        let square = try #require(list.items.first { $0.size == LayoutSize(width: 10, height: 10) })
        #expect(square.frame == LayoutPoint(x: 45, y: 35))
    }

    @Test func positionWithAPointMatchesPositionWithCoordinates() throws {
        let list = draw(Color.red.frame(width: 10, height: 10).position(CGPoint(x: 20, y: 30)).frame(width: 200, height: 100))
        let square = try #require(list.items.first { $0.size == LayoutSize(width: 10, height: 10) })
        #expect(square.frame == LayoutPoint(x: 15, y: 25))
    }

    @Test func borderDrawsAStrokeInsideTheViewsFrame() throws {
        let list = draw(Color.clear.frame(width: 40, height: 20).border(Color.red, width: 2))
        let stroke = try #require(list.items.first {
            if case .strokeRect? = $0.content { true } else { false }
        })
        guard case let .strokeRect(r, _, _, _, lineWidth)? = stroke.content else { return }
        #expect(r == 1 && lineWidth == 2)
        #expect(stroke.frame == LayoutPoint(x: 1, y: 1))
        #expect(stroke.size == LayoutSize(width: 38, height: 18))
    }
}
