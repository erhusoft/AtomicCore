import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Mounted {
    let host = GraphHost(sharedGraph: Graph())
    private var outputs: ViewOutputs?

    init<V: View>(_ view: V) {
        host.onInstantiateOutputs = { [unowned self] h in
            outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
    }

    /// The texts drawn, top to bottom, with where each one is.
    var texts: [(String, LayoutPoint)] {
        host.render(at: Time(seconds: 0)) { _ in }
        return (outputs?[DisplayListOutputKey.self]?.value.items ?? []).compactMap { item in
            if case let .text(string, _, _, _, _, _, _, _, _) = item.content { return (string, item.frame) }
            return nil
        }
    }
}

private struct Twelve: View {
    var body: some View {
        VStack {
            Text("1"); Text("2"); Text("3"); Text("4"); Text("5"); Text("6")
            Text("7"); Text("8"); Text("9"); Text("10"); Text("11"); Text("12")
        }
    }
}

private struct ThreeLoose: View {
    var body: some View {
        Text("a")
        Text("b")
        Text("c")
    }
}

/// A builder takes any number of views, as Apple's, and they all go through the same tuple.
@Suite(.serialized) @MainActor
struct ViewBuilderArityTests {
    @Test func twoViewsAreATupleOfThem() {
        let built = ViewBuilder.buildBlock(Text("a"), Text("b"))
        #expect(type(of: built) == TupleView<(Text, Text)>.self)
        let more = ViewBuilder.buildBlock(Text("a"), Text("b"), Text("c"), Text("d"), Text("e"), Text("f"))
        #expect(type(of: more) == TupleView<(Text, Text, Text, Text, Text, Text)>.self)
    }

    @Test func twelveViewsAreAllDrawnInOrder() {
        let texts = Mounted(Twelve()).texts
        #expect(texts.map(\.0) == (1...12).map(String.init))
        #expect(zip(texts, texts.dropFirst()).allSatisfy { $0.1.y < $1.1.y })
    }

    @Test func looseViewsGoInAColumn() {
        let texts = Mounted(ThreeLoose()).texts
        #expect(texts.map(\.0) == ["a", "b", "c"])
        #expect(Set(texts.map(\.1.x)).count == 1)
        #expect(zip(texts, texts.dropFirst()).allSatisfy { $0.1.y < $1.1.y })
    }
}
