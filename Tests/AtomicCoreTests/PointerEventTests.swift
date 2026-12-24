import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Log {
    var taps: [String] = []
}

private final class Probe {
    var change: (() -> Void)?
}

private struct Counter: View {
    @State var count = 0
    let log: Log

    var body: some View {
        Text("count \(count)").onTapGesture {
            count += 1
            log.taps.append("count \(count)")
        }
    }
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
    private var clock = 0.0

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

    /// The middle of the first text that reads `string`.
    func center(of string: String) -> LayoutPoint {
        for item in outputs?[DisplayListOutputKey.self]?.value.items ?? [] {
            if case let .text(drawn, _, _, _, _, _, _, _, _) = item.content, drawn == string {
                return LayoutPoint(x: item.frame.x + item.size.width / 2, y: item.frame.y + item.size.height / 2)
            }
        }
        return LayoutPoint(x: -1000, y: -1000)
    }

    /// Presses at `start`, releases at `end`, and renders what changed.
    func click(_ start: LayoutPoint, release end: LayoutPoint? = nil, held: Double = 0.05) {
        host.send(.down(start, time: clock))
        host.send(.up(end ?? start, time: clock + held))
        clock += held + 0.05
        render()
    }

    func click(_ string: String) {
        click(center(of: string))
    }
}

private struct Ring: Shape {
    func path(in rect: LayoutRect) -> Path {
        var path = Path(rect)
        path.addRect(LayoutRect(x: 10, y: 10, width: 20, height: 20))
        return path
    }
}

private func offset(_ point: LayoutPoint, by dx: Double) -> LayoutPoint {
    LayoutPoint(x: point.x + dx, y: point.y)
}

@Suite(.serialized) @MainActor
 struct PointerEventTests {
    @Test func cursorRespectsDrawingOrderAndBarriers() {
        let layered = Mounted(ZStack {
            Text("back").frame(width: 120, height: 40)._pointerCursor(.openHand)
            Text("front").frame(width: 60, height: 24)._pointerCursor(.pointingHand)
        })
        let front = layered.center(of: "front")
        #expect(layered.host.cursor(at: front) == .pointingHand)
        #expect(layered.host.cursor(at: offset(front, by: 45)) == .openHand)

        let covered = Mounted(ZStack {
            Text("back").frame(width: 120, height: 40)._pointerCursor(.openHand)
            Text("overlay").frame(width: 120, height: 40)._barrier {}
        })
        #expect(covered.host.cursor(at: covered.center(of: "overlay")) == .arrow)
    }

    @Test func aTapReachesTheViewUnderThePointer() {
        let log = Log()
        let view = Mounted(VStack {
            Text("first").onTapGesture { log.taps.append("first") }
            Text("second").onTapGesture { log.taps.append("second") }
        }.padding(20))
        view.click("second")
        view.click("first")
        view.click(LayoutPoint(x: 1, y: 1))
        #expect(log.taps == ["second", "first"])
    }

    @Test func theViewInFrontAndTheInnerViewWin() {
        let log = Log()
        let layered = Mounted(ZStack {
            Text("under").onTapGesture { log.taps.append("under") }
            Text("over!").onTapGesture { log.taps.append("over") }
        })
        layered.click("over!")
        let nested = Mounted(HStack {
            Text("inner").onTapGesture { log.taps.append("inner") }
            Text("outer")
        }.onTapGesture { log.taps.append("row") })
        nested.click("inner")
        nested.click("outer")
        #expect(log.taps == ["over", "inner", "row"])
    }

    @Test func allowsHitTestingPassesThroughVisibleContent() {
        let log = Log()
        let view = Mounted(ZStack {
            Text("back").frame(width: 80, height: 30).onTapGesture { log.taps.append("back") }
            VStack { Text("front").frame(width: 80, height: 30).onTapGesture { log.taps.append("front") } }
                .allowsHitTesting(false)
        })
        let front = view.center(of: "front")
        #expect(front.x > 0)
        view.click(front)
        #expect(log.taps == ["back"])
    }

    @Test func contentShapeControlsHitTestingBeforeAndAfterTheGesture() {
        let log = Log()
        let view = Mounted(HStack(spacing: 0) {
            Color.red.frame(width: 40, height: 40).contentShape(Circle()).onTapGesture { log.taps.append("circle") }
            Color.blue.frame(width: 40, height: 40).onTapGesture { log.taps.append("ring") }
                .contentShape(.interaction, Ring(), eoFill: true)
        })
        view.click(LayoutPoint(x: 1, y: 1))
        view.click(LayoutPoint(x: 20, y: 20))
        view.click(LayoutPoint(x: 60, y: 20))
        view.click(LayoutPoint(x: 42, y: 2))
        #expect(log.taps == ["circle", "ring"])
    }

    @Test func releasingAwayFromTheViewCancels() {
        let log = Log()
        let view = Mounted(Text("tap me").onTapGesture { log.taps.append("tap") })
        view.click(view.center(of: "tap me"), release: offset(view.center(of: "tap me"), by: 200))
        view.click(view.center(of: "tap me"), held: 2)
        #expect(log.taps.isEmpty)
    }

    @Test func aDoubleTapNeedsTwoTaps() {
        let log = Log()
        let view = Mounted(Text("twice").onTapGesture(count: 2) { log.taps.append("double") })
        view.click("twice")
        #expect(log.taps.isEmpty)
        view.click("twice")
        #expect(log.taps == ["double"])
    }

    @Test func theActionChangesStateAndSeesIt() {
        let log = Log()
        let view = Mounted(Counter(log: log))
        view.click("count 0")
        view.click("count 1")
        #expect(log.taps == ["count 1", "count 2"])
    }

    @Test func aViewThatDisappearsStopsReceiving() {
        let log = Log()
        let probe = Probe()
        let view = Mounted(Changing(probe: probe) { changed in
            VStack {
                if !changed {
                    Text("gone").onTapGesture { log.taps.append("gone") }
                }
                Text("stays")
            }
        })
        let point = view.center(of: "gone")
        probe.change?()
        view.render()
        view.click(point)
        #expect(log.taps.isEmpty)
    }

    @Test func eachRowOfAForEachHasItsOwnAction() {
        let log = Log()
        let view = Mounted(VStack {
            ForEach(["a", "b", "c"], id: \.self) { name in
                Text(name).onTapGesture { log.taps.append(name) }
            }
        })
        view.click("c")
        view.click("a")
        #expect(log.taps == ["c", "a"])
    }

    @Test func aPressFiresOnReleaseInsideHoweverLong() {
        let log = Log()
        let view = Mounted(Text("hold")._onPress { log.taps.append("press") })
        view.click(view.center(of: "hold"), held: 3)
        #expect(log.taps == ["press"])
    }
}

private struct HeldGesture: _RemoveGlobalActorIsolation, Gesture, _LongPressProviding {
    typealias Value = Bool
    typealias Body = Never
    let _longPress: _LongPressSettings
}

extension PointerEventTests {
    @Test func longPressDeadlineDistanceAndSingleDelivery() {
        var count = 0
        var pressing: [Bool] = []
        let view = Mounted(Text("hold").gesture(HeldGesture(_longPress:
            _LongPressSettings(duration: 0.5, distance: 10, pressing: { pressing.append($0) }))
            .onEnded { if $0 { count += 1 } }))
        let point = view.center(of: "hold")
        view.host.send(.down(point, time: 1))
        #expect(view.host.longPressDeadline == 1.5)
        view.host.send(.move(offset(point, by: 10), time: 1.49))
        #expect(count == 0)
        view.host.advanceLongPress(at: 1.5)
        view.host.advanceLongPress(at: 2)
        view.host.send(.up(point, time: 3))
        #expect(count == 1)
        #expect(pressing == [true, false])
    }

    @Test func disappearingLongPressCancelsBeforeItsDeadline() {
        let probe = Probe()
        var pressing: [Bool] = []
        var count = 0
        let view = Mounted(Changing(probe: probe) { changed in
            VStack {
                if !changed {
                    Text("hold").gesture(HeldGesture(_longPress:
                        _LongPressSettings(duration: 0.5, distance: 10, pressing: { pressing.append($0) },
                                           action: { count += 1 })))
                }
            }
        })
        view.host.send(.down(view.center(of: "hold"), time: 0))
        probe.change?()
        view.render()
        view.host.advanceLongPress(at: 0.1)
        #expect(view.host.longPressDeadline == nil)
        #expect(pressing == [true, false])
        view.host.advanceLongPress(at: 1)
        #expect(count == 0)
    }
}
