import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Log {
    var fractions: [Double] = []
    var events: [String] = []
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
        host.render(at: Time(seconds: 0)) { _ in }
    }

    var items: [DisplayListItem] {
        frame += 0.1
        host.render(at: Time(seconds: frame)) { _ in }
        return outputs?[DisplayListOutputKey.self]?.value.items ?? []
    }

    /// The thumb of the slider track.
    var thumb: DisplayListItem? {
        items.first { if case .ellipse = $0.content { return true } else { return false } }
    }

    func down(_ x: Double, _ y: Double) {
        host.send(.down(LayoutPoint(x: x, y: y), time: 0))
    }

    func up(_ x: Double, _ y: Double) {
        host.send(.up(LayoutPoint(x: x, y: y), time: 0.1))
    }
}

private func field(_ name: String, _ log: Log) -> some View {
    Text(name)._onTextInput(
        focus: { log.events.append("\(name) \($0 ? "focused" : "blurred")") },
        input: { log.events.append("\(name) \($0)") })
}

@Suite(.serialized) @MainActor
 struct DragAndTypingTests {
    @Test func aSliderTrackFollowsTheDrag() {
        let log = Log()
        let view = Mounted(_SliderTrack(fraction: 0.5) { log.fractions.append($0) }.frame(width: 116))
        view.down(58, 10)
        view.host.send(.move(LayoutPoint(x: 33, y: 10), time: 0.05))
        view.host.send(.move(LayoutPoint(x: -50, y: 90), time: 0.06))
        view.up(500, 10)
        view.host.send(.move(LayoutPoint(x: 58, y: 10), time: 0.2))
        #expect(log.fractions == [0.5, 0.25, 0, 1])
    }

    @Test func theThumbSitsAtItsFraction() {
        for (fraction, x) in [(0.0, 0.0), (0.5, 50.0), (1.0, 100.0), (2.0, 100.0)] {
            let view = Mounted(_SliderTrack(fraction: fraction) { _ in }.frame(width: 116))
            #expect(view.thumb?.frame.x == CGFloat(x))
        }
    }

    @Test func typingGoesToTheFieldThatWasClicked() {
        let log = Log()
        let view = Mounted(VStack(alignment: .leading, spacing: 0) {
            field("one", log)
            field("two", log)
        })
        #expect(!view.host.send(TextInputEvent.insert("lost")))
        view.down(4, 30)
        view.host.send(TextInputEvent.insert("a"))
        view.down(4, 30)
        view.down(4, 10)
        view.host.send(TextInputEvent.deleteBackward)
        view.down(200, 200)
        #expect(!view.host.send(TextInputEvent.insert("lost")))
        #expect(log.events == [
            "two focused", "two insert(\"a\")", "two blurred", "one focused", "one deleteBackward", "one blurred",
        ])
    }
}
