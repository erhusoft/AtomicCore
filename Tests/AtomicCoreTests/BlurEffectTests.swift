import Testing
import AtomicGraph
import AtomicRender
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

@Suite(.serialized) @MainActor
 struct BlurEffectTests {
    @Test func aBlurredViewIsWrappedInABlurEffect() {
        let items = draw(Color.red.frame(width: 40, height: 20).blur(radius: 3)).items
        #expect(items.first?.content == .beginBlur(radius: 3, isOpaque: false))
        #expect(items.first?.size == LayoutSize(width: 40, height: 20))
        #expect(items.last?.content == .endEffect)
    }

    @Test func theBlurBecomesABlurLayerForTheRenderer() throws {
        let list = try draw(Color.red.frame(width: 40, height: 20).blur(radius: 3, opaque: true)).renderDisplayList()
        #expect(list.commands.first == .beginBlur(radius: 3, bounds: RenderRect(x: 0, y: 0, width: 40, height: 20)))
        #expect(list.commands.last == .endBlur)
    }

    @Test func aZeroRadiusAddsNothing() {
        let items = draw(Color.red.frame(width: 40, height: 20).blur(radius: 0)).items
        #expect(!items.contains { if case .beginBlur? = $0.content { true } else { false } })
    }
}
