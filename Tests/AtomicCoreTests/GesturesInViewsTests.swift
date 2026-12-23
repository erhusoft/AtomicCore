import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Log {
    var events: [String] = []
}

private final class Mounted {
    let host = GraphHost(sharedGraph: Graph())
    private var outputs: ViewOutputs?
    var time = 0.0

    init<V: View>(_ view: V) {
        host.onInstantiateOutputs = { [unowned self] h in
            outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        host.render(at: Time(seconds: 0)) { _ in }
        _ = host.reconcileFocus()
        host.render(at: Time(seconds: 0)) { _ in }
    }

    /// Taps at `point`, a little after the last tap.
    func tap(_ x: Double = 50, _ y: Double = 50) {
        time += 0.1
        host.send(.down(LayoutPoint(x: x, y: y), time: time))
        time += 0.05
        host.send(.up(LayoutPoint(x: x, y: y), time: time))
    }

    /// Lets `seconds` go by with no taps, and the host see to what was waiting.
    func wait(_ seconds: Double) {
        time += seconds
        _ = host.advanceLongPress(at: time)
    }
}

/// A square of 100 points that hears `gesture`.
private func square<G: Gesture>(_ gesture: G, including mask: GestureMask = .all) -> some View {
    Color(red: 0, green: 0, blue: 1).frame(width: 100, height: 100).gesture(gesture, including: mask)
}

@Suite(.serialized) @MainActor
 struct GesturesInViewsTests {
    @Test func anExclusiveDoubleTapWaitsBeforeTheSingleTap() {
        let log = Log()
        let gesture = TapGesture(count: 2).onEnded { log.events.append("double") }
            .exclusively(before: TapGesture().onEnded { log.events.append("single") })
        let view = Mounted(square(gesture))

        view.tap()
        #expect(log.events.isEmpty)
        #expect(view.host.longPressDeadline != nil)
        view.tap()
        #expect(log.events == ["double"])
        #expect(view.host.longPressDeadline == nil)

        view.wait(1)
        view.tap()
        #expect(log.events == ["double"])
        view.wait(0.2)
        #expect(log.events == ["double"])
        view.wait(0.5)
        #expect(log.events == ["double", "single"])
    }

    @Test func anExclusiveSingleTapBeforeADoubleTapAlwaysWins() {
        let log = Log()
        let gesture = TapGesture().onEnded { log.events.append("single") }
            .exclusively(before: TapGesture(count: 2).onEnded { log.events.append("double") })
        let view = Mounted(square(gesture))
        view.tap()
        view.tap()
        #expect(log.events == ["single", "single"])
        #expect(view.host.longPressDeadline == nil)
    }

    @Test func composedGesturesHandTheirValuesOn() {
        let log = Log()
        let exclusive = TapGesture(count: 2).map { "two" }.exclusively(before: TapGesture().map { 1 })
            .onEnded { value in
                switch value {
                case .first(let word): log.events.append("first \(word)")
                case .second(let number): log.events.append("second \(number)")
                }
            }
        let view = Mounted(square(exclusive))
        view.tap()
        view.tap()
        view.wait(1)
        view.tap()
        view.wait(1)
        #expect(log.events == ["first two", "second 1"])

        log.events = []
        let together = TapGesture().map { "a" }.simultaneously(with: TapGesture().map { 2 })
            .onChanged { log.events.append("changed \($0.first ?? "-") \($0.second ?? 0)") }
            .onEnded { log.events.append("ended \($0.first ?? "-") \($0.second ?? 0)") }
        Mounted(square(together)).tap()
        #expect(log.events == ["changed a 2", "ended a 2"])
        #expect(SimultaneousGesture<TapGesture, TapGesture>.Value(first: (), second: nil).second == nil)
    }

    @Test func simultaneousTapsWithDifferentCountsKeepTheFirstValue() {
        let log = Log()
        let gesture = TapGesture().map { "single" }.simultaneously(with: TapGesture(count: 2).map { "double" })
            .onEnded { log.events.append("\($0.first ?? "-") \($0.second ?? "-")") }
        let view = Mounted(square(gesture))

        view.tap()
        #expect(log.events.isEmpty)
        #expect(view.host.longPressDeadline != nil)
        view.tap()
        #expect(log.events == ["single double"])

        view.wait(1)
        view.tap()
        #expect(view.host.longPressDeadline != nil)
        view.wait(0.6)
        #expect(log.events == ["single double", "single -"])
    }

    @Test func anyGestureAndMappedGesturesAreHeard() {
        let log = Log()
        Mounted(square(AnyGesture(TapGesture().onEnded { log.events.append("any") }))).tap()
        Mounted(square(TapGesture().map { 7 }.onEnded { log.events.append("mapped \($0)") })).tap()
        Mounted(square(AnyGesture(TapGesture().map { "x" }).onEnded { log.events.append("erased \($0)") })).tap()
        #expect(log.events == ["any", "mapped 7", "erased x"])
    }

    @Test func theMaskChoosesBetweenTheGestureAndTheOnesInside() {
        func taps(_ mask: GestureMask) -> [String] {
            let log = Log()
            let child = Color(red: 0, green: 0, blue: 1).frame(width: 40, height: 40)
                .onTapGesture { log.events.append("child") }
            let parent = VStack { child }.frame(width: 100, height: 100).contentShape(Rectangle())
                .gesture(TapGesture().onEnded { log.events.append("parent") }, including: mask)
            let view = Mounted(parent)
            view.tap(50, 50)
            view.tap(5, 5)
            return log.events
        }
        #expect(taps(.all) == ["child", "parent"])
        #expect(taps(.subviews) == ["child"])
        #expect(taps(.gesture) == ["parent", "parent"])
        #expect(taps(.none) == [])
    }

    @Test func onlyInteractionShapesChangeWhereATapLands() {
        func corner(_ kind: ContentShapeKinds) -> Bool {
            var tapped = false
            let view = Color(red: 0, green: 0, blue: 1).frame(width: 100, height: 100)
                .contentShape(kind, Circle())
                .onTapGesture { tapped = true }
            Mounted(view).tap(3, 3)
            return tapped
        }
        #expect(corner(.interaction) == false)
        #expect(corner(.dragPreview))
        #expect(corner([.dragPreview, .interaction]) == false)
    }

    @Test func keysArriveWithTheirModifiers() {
        let log = Log()
        let view = Color(red: 0, green: 0, blue: 0).frame(width: 100, height: 20)
            ._focusable(true) { _ in }
            ._onKeyInput { input in
                log.events.append("\(input.key) \(input.modifiers.contains(.command)) \(input.modifiers.contains(.shift))")
                return input.modifiers == [.command, .shift]
            }
        let mounted = Mounted(view)
        mounted.tap(4, 10)
        mounted.host.render(at: Time(seconds: 1)) { _ in }
        #expect(mounted.host.send(key: _KeyInput(key: "s", characters: "S", modifiers: [.command, .shift], phase: .down)))
        #expect(!mounted.host.send(key: _KeyInput(key: "s", characters: "s", modifiers: [.option], phase: .down)))
        #expect(log.events == ["s true true", "s false false"])
        #expect(EventModifiers.all.contains([.capsLock, .control, .numericPad, .function]))
    }
}
