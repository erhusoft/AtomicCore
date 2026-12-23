import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Log {
    var events: [String] = []
}

private final class Probe {
    var change: ((String?) -> Void)?
    var current: (() -> String?)?
}

private struct Fields: View {
    @State var focus: String?
    let probe: Probe
    let log: Log

    var body: some View {
        probe.change = { focus = $0 }
        probe.current = { focus }
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(["one", "two"], id: \.self) { name in
                field(name, log)
                    ._focusRequest(get: { focus == name }, set: { focus = $0 ? name : (focus == name ? nil : focus) })
            }
        }
    }
}

private func field(_ name: String, _ log: Log) -> some View {
    Text(name)._onTextInput(
        focus: { log.events.append("\(name) \($0 ? "focused" : "blurred")") },
        input: { log.events.append("\(name) \($0)") })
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

    /// Renders and lets focus requests take effect, as a hosting view does.
    func render() {
        frame += 0.1
        host.render(at: Time(seconds: frame)) { _ in }
        if host.reconcileFocus() {
            frame += 0.1
            host.render(at: Time(seconds: frame)) { _ in }
        }
    }

    var items: [DisplayListItem] { outputs?[DisplayListOutputKey.self]?.value.items ?? [] }

    var textAlphas: [Double] {
        items.compactMap {
            if case let .text(_, _, _, _, _, _, _, _, alpha) = $0.content { return alpha } else { return nil }
        }
    }

    func click(_ y: Double) {
        host.send(.down(LayoutPoint(x: 4, y: y), time: 0))
        host.send(.up(LayoutPoint(x: 4, y: y), time: 0.1))
        render()
    }

    func send(_ input: TextInputEvent) {
        host.send(input)
        render()
    }
}

@Suite(.serialized) @MainActor
 struct FocusAndDisabledTests {
    @Test func tabMovesThroughTheFieldsAndBack() {
        let log = Log()
        let view = Mounted(VStack { field("one", log); field("two", log) })
        for event in [TextInputEvent.focusNext, .focusNext, .focusNext, .focusPrevious] {
            view.send(event)
        }
        #expect(log.events == [
            "one focused", "one blurred", "two focused", "two blurred", "one focused", "one blurred", "two focused",
        ])
    }

    @Test func returnSubmits() {
        let log = Log()
        let view = Mounted(VStack { field("one", log) }.onSubmit { log.events.append("submitted") })
        view.send(.focusNext)
        view.send(.submit)
        #expect(log.events == ["one focused", "one submit", "submitted"])
    }

    @Test func disabledViewsDoNotAnswerAndKeepTheirInk() {
        let log = Log()
        let view = Mounted(VStack(alignment: .leading, spacing: 0) {
            Text("tap").onTapGesture { log.events.append("tap") }
            Text("press")._onPress { log.events.append("press") }
            field("one", log)
        }.disabled(true))
        view.click(10)
        view.click(30)
        view.click(50)
        view.send(.focusNext)
        #expect(log.events.isEmpty)
        // Each control says how it looks when it is disabled. What the app draws stays the same.
        #expect(view.textAlphas == [Double](repeating: 216.0 / 255, count: 3))
    }

    @Test func aChildCannotEnableWhatItsParentDisabled() {
        let log = Log()
        let view = Mounted(VStack {
            Text("press")._onPress { log.events.append("press") }.disabled(false)
        }.disabled(true))
        view.click(10)
        #expect(log.events.isEmpty)
    }

    @Test func focusFollowsTheStateAndTheStateFollowsFocus() {
        let probe = Probe()
        let log = Log()
        let view = Mounted(Fields(probe: probe, log: log))
        probe.change?("two")
        view.render()
        view.send(.insert("a"))
        #expect(log.events == ["two focused", "two insert(\"a\")"])
        view.click(10)
        #expect(probe.current?() == "one")
        probe.change?(nil)
        view.render()
        view.send(.insert("b"))
        #expect(log.events.last == "one blurred")
        view.click(30)
        #expect(probe.current?() == "two")
    }
}
