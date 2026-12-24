import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Log {
    var ran: [String] = []
}

private enum Outer { case plain, high, simultaneous }

private struct Nested: _RemoveGlobalActorIsolation, View {
    let log: Log
    let outer: Outer

    var body: some View {
        let child = Color(red: 0, green: 0, blue: 1).frame(width: 40, height: 40)
            .onTapGesture { log.ran.append("child") }
        let parent = VStack { child }.frame(width: 100, height: 100).contentShape(Rectangle())
        let tap = TapGesture().onEnded { log.ran.append("parent") }
        switch outer {
        case .plain: return AnyView(parent.gesture(tap))
        case .high: return AnyView(parent.highPriorityGesture(tap))
        case .simultaneous: return AnyView(parent.simultaneousGesture(tap))
        }
    }
}

private func tapped(_ outer: Outer, at point: LayoutPoint = LayoutPoint(x: 50, y: 50)) -> [String] {
    let log = Log()
    let host = GraphHost(sharedGraph: Graph())
    let view = Nested(log: log, outer: outer)
    host.onInstantiateOutputs = { h in
        _ = h.makeRootView(view) { value, inputs in Nested._makeView(view: value, inputs: inputs) }
    }
    host.instantiateIfNeeded()
    host.render(at: Time(seconds: 0)) { _ in }
    _ = host.send(.down(point, time: 0))
    _ = host.send(.up(point, time: 0.05))
    return log.ran
}

@Suite(.serialized) @MainActor
 struct GesturePriorityTests {
    @Test func theInnerGestureWinsByDefault() {
        #expect(tapped(.plain) == ["child"])
    }

    @Test func aHighPriorityGestureWinsOverTheOnesInside() {
        #expect(tapped(.high) == ["parent"])
    }

    @Test func aSimultaneousGestureRunsTogetherWithTheOneInside() {
        #expect(tapped(.simultaneous) == ["child", "parent"])
    }

    @Test func outsideTheChildOnlyTheParentRuns() {
        for outer in [Outer.plain, .high, .simultaneous] {
            #expect(tapped(outer, at: LayoutPoint(x: 5, y: 5)) == ["parent"], "\(outer)")
        }
    }
}
