import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

/// One point per character, lines of seven.
private struct Narrow: PlatformTextMeasurer {
    func size(of text: Text, proposal: ProposedLayoutSize) -> LayoutSize {
        LayoutSize(width: Double(text.rawString.count), height: text.measuredStyle.size + (text.measuredStyle.isBold ? 1 : 0))
    }
}

@Suite @MainActor
 struct TextMeasurerTests {
    @Test func theEnvironmentMeasurerSizesTheText() {
        let host = GraphHost(sharedGraph: Graph())
        var outputs: ViewOutputs?
        let view = Text("abc").font(.system(size: 30, weight: .bold)).environment(\.textMeasurer, Narrow())
        host.onInstantiateOutputs = { h in
            outputs = h.makeRootView(view) { value, inputs in type(of: view)._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        host.render(at: Time(seconds: 0)) { _ in }
        let items = withExtendedLifetime(host) { outputs?[DisplayListOutputKey.self]?.value.items ?? [] }
        #expect(items.map(\.size) == [LayoutSize(width: 3, height: 31)])
    }
}
