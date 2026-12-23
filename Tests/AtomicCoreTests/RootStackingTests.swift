import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private struct Pair: View {
    var body: some View {
        Text("first")
        Text("second")
    }
}

private struct Branches: View {
    let which: Int

    var body: some View {
        if which == 0 { Text("zero") }
        if which == 1 {
            Text("first")
            Text("second")
        }
        if which == 2 { Text("two") }
    }
}

private struct Rows: View {
    var body: some View {
        ForEach(["first", "second"], id: \.self) { Text($0) }
    }
}

@Suite @MainActor
 struct RootStackingTests {
    /// Where the texts of a root view end up, in a viewport of 200 by 200.
    private func texts<V: View>(_ view: V) -> [(string: String, x: Double, y: Double, height: Double)] {
        let host = GraphHost(sharedGraph: Graph())
        host.setViewportSize(LayoutSize(width: 200, height: 200))
        var outputs: ViewOutputs?
        host.onInstantiateOutputs = { h in
            outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        var items: [DisplayListItem] = []
        host.render(at: Time(seconds: 0)) { _ in items = outputs?[DisplayListOutputKey.self]?.value.items ?? [] }
        return items.compactMap {
            guard case let .text(string, _, _, _, _, _, _, _, _)? = $0.content else { return nil }
            return (string, Double($0.frame.x), Double($0.frame.y), Double($0.size.height))
        }
    }

    @Test func severalViewsAtTheRootAreStackedAndCentered() {
        for found in [texts(Pair()), texts(Branches(which: 1)), texts(Rows())] {
            #expect(found.map(\.string) == ["first", "second"])
            guard found.count == 2 else { continue }
            #expect(found[1].y == found[0].y + found[0].height + 8)
            // Each one is centred, so the narrower line starts further in.
            #expect(found[0].x > found[1].x)
        }
    }

    @Test func aRootOfAbsentViewsButOneIsCentered() throws {
        let alone = try #require(texts(Branches(which: 2)).first)
        let plain = try #require(texts(Text("two")).first)
        #expect(alone.x == plain.x && alone.y == plain.y)
    }
}
