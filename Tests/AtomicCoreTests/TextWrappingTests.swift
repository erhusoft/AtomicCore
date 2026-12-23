import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Probe {
    var change: (() -> Void)?
}

private struct Changing<Content: View>: View {
    @State var changed = false
    let probe: Probe
    let content: (Bool) -> Content

    var body: some View {
        probe.change = { changed = true }
        return content(changed)
    }
}

private final class Mounted {
    let host = GraphHost(sharedGraph: Graph())
    private var outputs: ViewOutputs?
    private var frame = 0.0

    init<V: View>(_ view: V) {
        host.onInstantiateOutputs = { [unowned self] h in
            outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        render()
    }

    func render() {
        host.render(at: Time(seconds: frame)) { _ in }
        frame += 0.1
    }

    var frames: [LayoutRect] {
        render()
        return (outputs?[DisplayListOutputKey.self]?.value.items ?? []).map {
            LayoutRect(origin: $0.frame, size: $0.size)
        }
    }
}

/// A text at 16 points, whose characters the default measurer makes 8 points wide and whose lines 20 points tall.
private func text(_ string: String) -> Text {
    Text(string).font(.system(size: 16))
}

private func measure(_ string: String, width: CGFloat?) -> LayoutSize {
    text(string).sizeThatFits(proposal: ProposedLayoutSize(width: width, height: nil))
}

/// 5 words of 4 letters: 24 characters, 192 points in one line.
private let sentence = "word word word word word"

@Suite(.serialized) @MainActor
 struct TextWrappingTests {
    @Test func aTextWrapsBetweenWords() {
        #expect(measure(sentence, width: nil) == LayoutSize(width: 192, height: 20))
        #expect(measure(sentence, width: .infinity) == LayoutSize(width: 192, height: 20))
        #expect(measure(sentence, width: 192) == LayoutSize(width: 192, height: 20))
        #expect(measure(sentence, width: 100) == LayoutSize(width: 72, height: 60))
    }

    @Test func aWordLongerThanTheLineIsSplit() {
        #expect(measure("abcdefgh", width: 24) == LayoutSize(width: 24, height: 60))
    }

    @Test func lineBreaksAreKept() {
        #expect(measure("ab\ncdef", width: nil) == LayoutSize(width: 32, height: 40))
    }

    @Test func aNarrowFrameWrapsWhatItDraws() {
        let view = Mounted(text(sentence).frame(width: 100))
        #expect(view.frames == [LayoutRect(x: 14, y: 0, width: 72, height: 60)])
    }

    @Test func theNextViewFollowsTheWrappedText() {
        let view = Mounted(VStack(alignment: .leading, spacing: 0) { text(sentence); text("end") }.frame(width: 100))
        #expect(view.frames.map(\.minY) == [0, 60])
    }

    @Test func wrappingFollowsState() {
        let probe = Probe()
        let view = Mounted(Changing(probe: probe) { changed in text(sentence).frame(width: changed ? 200 : 100) })
        #expect(view.frames.first?.height == 60)
        probe.change?()
        #expect(view.frames.first?.height == 20)
    }
}
