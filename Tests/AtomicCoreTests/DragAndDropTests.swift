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
    }

    /// Presses at the first point, moves through the others and releases at the last.
    func drag(_ points: [(Double, Double)]) {
        let points = points.map { LayoutPoint(x: $0.0, y: $0.1) }
        host.send(.down(points[0], time: 0))
        for (index, point) in points.dropFirst().enumerated() {
            host.send(.move(point, time: 0.1 * Double(index + 1)))
        }
        host.send(.up(points[points.count - 1], time: 1))
        render()
    }
}

private func box(_ width: Double = 100) -> some View {
    Color(red: 0, green: 0, blue: 0).frame(width: width, height: 40)
}

/// A drop target that takes payloads whose first item is in `takes`, and logs what happens to it.
private func target(_ name: String, _ log: Log, takes: Set<String> = ["card"], types: [String] = []) -> _DropTarget {
    _DropTarget(
        types: types,
        accepts: { payload in (payload.items.first as? String).map(takes.contains) ?? false },
        targeted: { log.events.append("\(name) \($0 ? "in" : "out")") },
        moved: { _ in },
        perform: { payload, point in
            log.events.append("\(name) got \(payload.items.first as? String ?? "?") at \(Int(point.x)),\(Int(point.y))")
            return true
        })
}

@Suite(.serialized) @MainActor
 struct DragAndDropTests {
    @Test func aDragFromASourceDropsItsPayloadWhereItIsReleased() {
        let log = Log()
        let view = Mounted(VStack(spacing: 0) {
            box()._onDragSource { _DragPayload(items: ["card"]) }
            box()._onDropTarget(target("bin", log))
        })
        view.drag([(10, 10), (10, 30), (20, 60), (30, 65)])
        #expect(log.events == ["bin in", "bin got card at 30,25", "bin out"])
    }

    @Test func aPressThatHardlyMovesIsNotADrag() {
        let log = Log()
        let view = Mounted(VStack(spacing: 0) {
            box()._onDragSource {
                log.events.append("made")
                return _DragPayload(items: ["card"])
            }
            box()._onDropTarget(target("bin", log))
        })
        view.drag([(10, 10), (11, 11), (10, 10)])
        #expect(log.events.isEmpty)
    }

    @Test func aButtonThatCanBeDraggedIsPressedByAClickAndDraggedByAMove() {
        let log = Log()
        let view = Mounted(VStack(spacing: 0) {
            box().modifier(_PressModifier(action: { log.events.append("pressed") },
                                          pressing: { log.events.append($0 ? "down" : "up") }))
                ._onDragSource { _DragPayload(items: ["card"]) }
            box()._onDropTarget(target("bin", log))
        })
        view.drag([(10, 10), (11, 11)])
        #expect(log.events == ["down", "up", "pressed"])
        log.events = []
        view.drag([(10, 10), (10, 30), (10, 60)])
        #expect(log.events == ["down", "up", "bin in", "bin got card at 10,20", "bin out"])
        log.events = []
        // Back where it started, the drag is still not a click.
        view.drag([(10, 10), (10, 30), (10, 10)])
        #expect(log.events == ["down", "up"])
    }

    @Test func onlyATargetThatAcceptsThePayloadTakesIt() {
        let log = Log()
        let view = Mounted(VStack(spacing: 0) {
            box()._onDragSource { _DragPayload(items: ["card"]) }
            box()._onDropTarget(target("outer", log))
                .overlay(box(50)._onDropTarget(target("picky", log, takes: ["photo"])))
        })
        view.drag([(10, 10), (50, 60), (50, 61)])
        #expect(log.events == ["outer in", "outer got card at 50,21", "outer out"])
    }

    @Test func movingBetweenTargetsLeavesOneAndEntersTheOther() {
        let log = Log()
        let view = Mounted(VStack(spacing: 0) {
            box()._onDragSource { _DragPayload(items: ["card"]) }
            box()._onDropTarget(target("a", log))
            box()._onDropTarget(target("b", log))
        })
        view.drag([(10, 10), (10, 50), (10, 90), (10, 130)])
        #expect(log.events == ["a in", "a out", "b in", "b out"])
    }

    @Test func aDisabledTargetTakesNothing() {
        let log = Log()
        let view = Mounted(VStack(spacing: 0) {
            box()._onDragSource { _DragPayload(items: ["card"]) }
            box()._onDropTarget(target("bin", log)).disabled(true)
        })
        view.drag([(10, 10), (10, 50), (10, 60)])
        #expect(log.events.isEmpty)
    }

    @Test func aDragFromOutsideIsOfferedToTheTargets() {
        let log = Log()
        let view = Mounted(VStack(spacing: 0) {
            box()._onDropTarget(target("a", log, types: ["public.text"]))
            box()._onDropTarget(target("b", log, takes: ["photo"], types: ["public.image", "public.text"]))
        })
        #expect(view.host.acceptedDropTypes() == ["public.text", "public.image"])
        let card = _DragPayload(items: ["card"])
        #expect(view.host.send(drag: .moved(card, LayoutPoint(x: 10, y: 10))))
        #expect(!view.host.send(drag: .moved(card, LayoutPoint(x: 10, y: 50))))
        #expect(view.host.send(drag: .moved(card, LayoutPoint(x: 10, y: 20))))
        #expect(view.host.send(drag: .exited) == false)
        #expect(view.host.send(drag: .moved(card, LayoutPoint(x: 10, y: 20))))
        #expect(view.host.send(drag: .dropped(card, LayoutPoint(x: 10, y: 20))))
        #expect(log.events == ["a in", "a out", "a in", "a out", "a in", "a got card at 10,20", "a out"])
    }
}
