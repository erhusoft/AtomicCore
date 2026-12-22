import Testing
import AtomicGraph
import AtomicRender
@_spi(Host) @testable import AtomicCore

private func displayList<V: View>(_ view: V) -> DisplayList {
    let host = GraphHost(sharedGraph: Graph())
    var outputs: ViewOutputs?
    host.onInstantiateOutputs = { h in
        outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
    }
    host.instantiateIfNeeded()
    host.render(at: Time(seconds: 1)) { _ in }
    return outputs?[DisplayListOutputKey.self]?.value ?? DisplayList(items: [])
}

private func contents<V: View>(_ view: V) -> [(DisplayListContent?, LayoutSize)] {
    displayList(view).items.map { ($0.content, $0.size) }
}

@Suite(.serialized) @MainActor
 struct ClipAndShadowTests {
    private let square = Color(red: 1, green: 0, blue: 0).frame(width: 40, height: 20)

    @Test func clippingSurroundsTheContentWithItsShape() {
        let size = LayoutSize(width: 40, height: 20)
        for (view, expected) in [
            (AnyView(square.clipped()), DisplayListContent.beginClip(cornerRadius: 0, isEllipse: false, antialiased: false)),
            (AnyView(square.cornerRadius(6)), .beginClip(cornerRadius: 6, isEllipse: false)),
            (AnyView(square.clipShape(Capsule())), .beginClip(cornerRadius: 10, isEllipse: false)),
        ] {
            let list = contents(view)
            #expect(list.count == 3)
            #expect(list.first?.0 == expected)
            #expect(list.first?.1 == size)
            #expect(list.last?.0 == .endEffect)
        }
        let circle = contents(square.clipShape(Circle()))
        #expect(circle.first?.0 == .beginClip(cornerRadius: 0, isEllipse: true))
        #expect(circle.first?.1 == LayoutSize(width: 20, height: 20))
    }

    @Test func clippedBoundsOverflowAndForwardsAntialiasing() throws {
        let view = Color.red.frame(width: 80, height: 20).frame(width: 40, height: 20)
        let rect = RenderRect(x: 0, y: 0, width: 40, height: 20)
        for antialiased in [false, true] {
            let list = displayList(view.clipped(antialiased: antialiased))
            #expect(list.items.map(\.size.width) == [40, 80, 40])
            #expect(list.items.map(\.frame.x) == [0, -20, 0])
            let path = RenderPath.rect(rect)
            let expected: RenderCommand = antialiased ? .clip(path) : .clipAliased(path)
            #expect(try list.renderDisplayList().commands.contains(expected))
        }
    }

    @Test func cornerRadiusSupportsDisablingAntialiasing() throws {
        let list = displayList(square.cornerRadius(6, antialiased: false))
        let rect = RenderRect(x: 0, y: 0, width: 40, height: 20)
        #expect(try list.renderDisplayList().commands.contains(
            .clipAliased(.continuousRoundedRect(rect, radius: 6))))
    }

    @Test func defaultShadowIsBlackAndDoesNotChangeLayout() {
        let list = contents(square.shadow(radius: 5))
        #expect(list.map { $0.1 } == Array(repeating: LayoutSize(width: 40, height: 20), count: 3))
        #expect(list.first?.0 == .beginShadow(radius: 5, x: 0, y: 0, red: 0, green: 0, blue: 0, alpha: 0.33))
    }

    @Test func aShadowSurroundsTheContent() {
        let list = contents(square.shadow(color: Color(red: 0, green: 0, blue: 1), radius: 3, x: 1, y: 2))
        #expect(list.first?.0 == .beginShadow(radius: 3, x: 1, y: 2, red: 0, green: 0, blue: 1, alpha: 1))
        #expect(list.last?.0 == .endEffect)
    }

    @Test func aFrameSmallerThanItsContentCentresIt() {
        let host = GraphHost(sharedGraph: Graph())
        var outputs: ViewOutputs?
        let view = Color(red: 1, green: 0, blue: 0).frame(width: 40, height: 40).frame(width: 40, height: 20)
        host.onInstantiateOutputs = { h in
            outputs = h.makeRootView(view) { value, inputs in type(of: view)._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        host.render(at: Time(seconds: 1)) { _ in }
        let item = outputs?[DisplayListOutputKey.self]?.value.items.first
        #expect(item?.size == LayoutSize(width: 40, height: 40))
        #expect(item?.frame.y == -10)
    }

    @Test func effectsAroundNothingTakeNoRoomInAStack() {
        let empty = contents(VStack(spacing: 10) { square; EmptyView().clipped() })
        #expect(empty.first?.1 == LayoutSize(width: 40, height: 20))
    }
}
