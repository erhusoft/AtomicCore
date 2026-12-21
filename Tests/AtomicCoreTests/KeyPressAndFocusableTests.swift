import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Log {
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
        render()
    }

    func render() {
        frame += 0.1
        host.render(at: Time(seconds: frame)) { _ in }
        if host.reconcileFocus() {
            frame += 0.1
            host.render(at: Time(seconds: frame)) { _ in }
        }
    }

    /// Clicks the row of 20 points that starts at `y`.
    func click(row y: Double) {
        host.send(.down(LayoutPoint(x: 4, y: y + 10), time: 0))
        host.send(.up(LayoutPoint(x: 4, y: y + 10), time: 0.1))
        render()
    }

    func send(_ input: TextInputEvent) {
        host.send(input)
        render()
    }

    @discardableResult
    func press(_ key: Character, _ phase: _KeyInput.Phase = .down) -> Bool {
        let taken = host.send(key: _KeyInput(key: key, characters: String(key), modifiers: [], phase: phase))
        render()
        return taken
    }
}

/// A row of 20 points that can take the keyboard.
private func row(_ name: String, _ log: Log) -> some View {
    Color(red: 0, green: 0, blue: 0).frame(width: 100, height: 20)
        ._focusable(true) { log.events.append("\(name) \($0 ? "focused" : "blurred")") }
}

/// Hears keys and takes those in `taken`.
private func hearing<V: View>(_ view: V, _ name: String, _ log: Log, taking taken: Set<Character> = []) -> some View {
    view._onKeyInput { input in
        log.events.append("\(name) \(input.key)")
        return taken.contains(input.key)
    }
}

@Suite(.serialized) @MainActor
 struct FocusableTests {
    @Test func aClickGivesAFocusableViewTheKeyboardAndAClickElsewhereTakesItAway() {
        let log = Log()
        let view = Mounted(VStack(spacing: 0) {
            row("a", log)
            Color(red: 0, green: 0, blue: 0).frame(width: 100, height: 20)
        })
        view.click(row: 0)
        #expect(log.events == ["a focused"])
        #expect(view.host.hasKeyboardFocus == false, "only a text input edits text")
        view.click(row: 20)
        #expect(log.events == ["a focused", "a blurred"])
    }

    @Test func aClickOnAButtonInsideStillFocusesTheView() {
        let log = Log()
        let view = Mounted(VStack(spacing: 0) {
            Color(red: 0, green: 0, blue: 0).frame(width: 100, height: 20)
                ._onPress { log.events.append("pressed") }
        }._focusable(true) { log.events.append($0 ? "focused" : "blurred") })
        view.click(row: 0)
        #expect(log.events == ["focused", "pressed"])
    }

    @Test func tabGoesThroughInputsAndFocusableViewsInOrder() {
        let log = Log()
        let view = Mounted(VStack(spacing: 0) {
            row("a", log)
            Text("b").frame(width: 100, height: 20)._onTextInput(
                focus: { log.events.append("b \($0 ? "focused" : "blurred")") }, input: { _ in })
            row("c", log)
        })
        view.send(.focusNext)
        view.send(.focusNext)
        view.send(.focusNext)
        view.send(.focusPrevious)
        #expect(log.events == [
            "a focused", "a blurred", "b focused", "b blurred", "c focused", "c blurred", "b focused",
        ])
    }

    @Test func aFocusRequestMovesTheKeyboardToAFocusableView() {
        let log = Log()
        var wanted = true
        let view = Mounted(row("a", log)._focusRequest(get: { wanted }, set: { wanted = $0 }))
        #expect(log.events == ["a focused"])
        view.click(row: 40)
        #expect(log.events == ["a focused", "a blurred"])
        #expect(wanted == false)
    }

    @Test func aViewThatIsNotFocusableOrIsDisabledNeverTakesTheKeyboard() {
        let log = Log()
        let view = Mounted(VStack(spacing: 0) {
            Color(red: 0, green: 0, blue: 0).frame(width: 100, height: 20)._focusable(false) { _ in
                log.events.append("off")
            }
            row("disabled", log).disabled(true)
        })
        view.click(row: 0)
        view.click(row: 20)
        view.send(.focusNext)
        #expect(log.events.isEmpty)
    }
}

@Suite(.serialized) @MainActor
 struct KeyInputTests {
    @Test func keysGoToTheFocusedViewAndOutwardUntilOneTakesThem() {
        let log = Log()
        let view = Mounted(hearing(VStack(spacing: 0) {
            hearing(row("a", log), "inner", log, taking: ["x"])
        }, "outer", log, taking: ["y"]))
        view.click(row: 0)
        log.events.removeAll()
        #expect(view.press("x"))
        #expect(view.press("y"))
        #expect(!view.press("z"))
        #expect(log.events == ["inner x", "inner y", "outer y", "inner z", "outer z"])
    }

    @Test func withoutFocusNoViewHearsKeys() {
        let log = Log()
        let view = Mounted(hearing(row("a", log), "a", log, taking: ["x"]))
        #expect(!view.press("x"))
        #expect(log.events.isEmpty)
    }

    @Test func onlyTheViewsAroundTheFocusedOneHear() {
        let log = Log()
        let view = Mounted(VStack(spacing: 0) {
            hearing(row("a", log), "a", log)
            hearing(row("b", log), "b", log)
        })
        view.click(row: 20)
        log.events.removeAll()
        view.press("x")
        #expect(log.events == ["b x"])
    }

    @Test func aTextInputWithTheKeyboardAlsoLetsTheViewsAroundHear() {
        let log = Log()
        let view = Mounted(hearing(Text("t").frame(width: 100, height: 20)._onTextInput(
            focus: { _ in }, input: { _ in }), "around", log, taking: ["\u{f700}"]))
        view.click(row: 0)
        #expect(view.press("\u{f700}"))
        #expect(view.press("\u{f700}", .up))
        #expect(log.events == ["around \u{f700}", "around \u{f700}"])
    }

    @Test func aDisabledViewDoesNotHearKeys() {
        let log = Log()
        let view = Mounted(VStack(spacing: 0) {
            hearing(row("a", log), "off", log).disabled(true)
            row("b", log)
        })
        view.click(row: 20)
        log.events.removeAll()
        view.press("x")
        #expect(log.events.isEmpty)
    }
}

@Suite @MainActor
 struct HelpTagTests {
    @Test func helpTagsAreWhereTheirViewsAre() {
        let view = Mounted(VStack(spacing: 0) {
            Color(red: 0, green: 0, blue: 0).frame(width: 100, height: 20)._help("first")
            Color(red: 0, green: 0, blue: 0).frame(width: 50, height: 30)._help("second")
            Color(red: 0, green: 0, blue: 0).frame(width: 50, height: 30)._help("")
        })
        let tags = view.host.helpTags()
        #expect(tags.map(\.text) == ["first", "second"])
        #expect(tags.map(\.rect) == [
            LayoutRect(x: 0, y: 0, width: 100, height: 20), LayoutRect(x: 25, y: 20, width: 50, height: 30),
        ])
    }
}
