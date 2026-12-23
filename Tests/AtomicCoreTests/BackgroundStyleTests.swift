import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Drawn<V: View> {
    let host = GraphHost(sharedGraph: Graph())
    private var outputs: ViewOutputs?

    init(_ view: V) {
        host.onInstantiateOutputs = { [unowned self] h in
            outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        host.render(at: Time(seconds: 1)) { _ in }
    }

    /// The colors of the filled rectangles, in drawing order, with their sizes.
    var fills: [(red: Double, green: Double, width: Double, height: Double)] {
        (outputs?[DisplayListOutputKey.self]?.value.items ?? []).compactMap { item in
            guard case let .fillRect(red, green, _, _)? = item.content else { return nil }
            return (red, green, Double(item.size.width), Double(item.size.height))
        }
    }
}

@Suite(.serialized) @MainActor
 struct BackgroundStyleTests {
    @Test func theEnvironmentStyleIsDrawnBehindAPlainBackground() {
        let view = Drawn(
            Color(red: 0, green: 1, blue: 0).frame(width: 10, height: 10)
                .padding(5)
                .background()
                .backgroundStyle(Color(red: 1, green: 0, blue: 0))
        )
        let fills = view.fills
        #expect(fills.count == 2)
        // Behind first, the size of the padded view.
        #expect(fills.first?.red == 1 && fills.first?.width == 20 && fills.first?.height == 20)
        #expect(fills.last?.green == 1)
    }

    @Test func theInnermostStyleWins() {
        let view = Drawn(
            Color(red: 0, green: 1, blue: 0).frame(width: 10, height: 10)
                .background()
                .backgroundStyle(Color(red: 0.5, green: 0, blue: 0))
                .backgroundStyle(Color(red: 1, green: 0, blue: 0))
        )
        #expect(view.fills.first?.red == 0.5)
    }

    @Test func withoutAStyleABackgroundUsesTheColorBehindText() {
        let view = Drawn(Color(red: 0, green: 1, blue: 0).frame(width: 10, height: 10).background())
        #expect(view.fills.count == 2)
        #expect(view.fills.first?.red == 1 && view.fills.first?.green == 1)
    }

    @Test func theStyleCanBeRead() {
        var environment = EnvironmentValues()
        #expect(environment.backgroundStyle == nil)
        environment.backgroundStyle = AnyShapeStyle(Color(red: 1, green: 0, blue: 0))
        #expect(environment.backgroundStyle != nil)
    }
}
