import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

/// Where the green rectangle of `view` is drawn.
@MainActor
private func green<V: View>(in view: V) -> LayoutRect? {
    let host = GraphHost(sharedGraph: Graph())
    var outputs: ViewOutputs?
    host.onInstantiateOutputs = { h in
        outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
    }
    host.instantiateIfNeeded()
    host.render(at: Time(seconds: 1)) { _ in }
    return (outputs?[DisplayListOutputKey.self]?.value.items ?? []).compactMap { item -> LayoutRect? in
        guard case let .fillRect(_, green, _, _)? = item.content, green == 1 else { return nil }
        return LayoutRect(x: item.frame.x, y: item.frame.y, width: item.size.width, height: item.size.height)
    }.first
}

@Suite @MainActor
struct LayerAlignmentTests {
    private let mark = Color(red: 0, green: 1, blue: 0).frame(width: 20, height: 10)
    private let base = Color(red: 1, green: 0, blue: 0).frame(width: 100, height: 50)

    @Test(arguments: [(Alignment.topLeading, 0.0, 0.0), (.topTrailing, 80, 0), (.center, 40, 20), (.bottom, 40, 40),
                      (.bottomTrailing, 80, 40), (.leading, 0, 20)])
    func aLayerIsPlacedByItsAlignment(alignment: Alignment, x: Double, y: Double) {
        let place = LayoutRect(x: x, y: y, width: 20, height: 10)
        #expect(green(in: base.overlay(alignment: alignment) { mark }) == place)
        #expect(green(in: base.background(alignment: alignment) { mark }) == place)
    }

    /// One with no width is placed by its alignment too, as in SwiftUI of macOS 15.8.3 [O: AtomicUI/Probes, `random-layout`].
    @Test func aLayerWithNoWidthIsPlacedByItsAlignment() {
        let thin = Color(red: 0, green: 1, blue: 0).frame(width: 0, height: 10)
        #expect(green(in: base.overlay(thin)) == LayoutRect(x: 50, y: 20, width: 0, height: 10))
        #expect(green(in: base.background(alignment: .bottomTrailing) { thin }) == LayoutRect(x: 100, y: 40, width: 0, height: 10))
    }

    @Test func aLargerLayerGoesPastBothSides() {
        let large = Color(red: 0, green: 1, blue: 0).frame(width: 140, height: 70)
        #expect(green(in: base.overlay(large)) == LayoutRect(x: -20, y: -10, width: 140, height: 70))
    }

    @Test func aLayerThatTakesWhatItIsOfferedFillsTheView() {
        #expect(green(in: base.overlay(Color(red: 0, green: 1, blue: 0))) == LayoutRect(x: 0, y: 0, width: 100, height: 50))
    }

    @Test func aSpacerLeavesTheOthersTheRoomTheyWant() {
        // Shared equally each would get 100; the spacer only keeps its minimum.
        let row = HStack(spacing: 0) {
            Color(red: 0, green: 1, blue: 0).frame(maxWidth: 140, maxHeight: 10)
            Spacer()
            Color(red: 1, green: 0, blue: 0).frame(width: 60, height: 10)
        }
        #expect(green(in: row.frame(width: 300, height: 10))?.width == 140)
        #expect(green(in: row.frame(width: 180, height: 10))?.width == 112)
    }
}
