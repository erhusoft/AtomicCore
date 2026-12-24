import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Probe {
    var move: (() -> Void)?
}

private struct Panel: _RemoveGlobalActorIsolation, View {
    @State var moved = false
    let probe: Probe
    let grouped: Bool

    var body: some View {
        probe.move = { moved.toggle() }
        let boxes = ZStack(alignment: .topLeading) {
            Color(red: 1, green: 0, blue: 0).frame(width: 10, height: 10)
            if moved {
                Color(red: 0, green: 0, blue: 1).frame(width: 10, height: 10)
            }
        }
        return Group {
            if grouped {
                boxes.geometryGroup()
            } else {
                boxes
            }
        }
        .padding(.leading, moved ? 100 : 0)
    }
}

private final class Mounted {
    let host = GraphHost(sharedGraph: Graph())
    let probe = Probe()
    var animator = DisplayListAnimator()
    private var outputs: ViewOutputs?

    init(grouped: Bool) {
        let view = Panel(probe: probe, grouped: grouped)
        host.onInstantiateOutputs = { [unowned self] h in
            outputs = h.makeRootView(view) { value, inputs in Panel._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        _ = positions(at: 0)
    }

    /// Where the red and the blue box are drawn at `time`.
    func positions(at time: Double) -> (red: Double?, blue: Double?) {
        host.render(at: Time(seconds: time + 1)) { _ in }
        let list = outputs?[DisplayListOutputKey.self]?.value.items ?? []
        var result: (red: Double?, blue: Double?) = (nil, nil)
        for item in animator.items(for: list, animation: host.takeChangeAnimation(), at: time) {
            guard case let .fillRect(red, _, blue, _)? = item.content else { continue }
            if red == 1 { result.red = item.frame.x }
            if blue == 1 { result.blue = item.frame.x }
        }
        return result
    }
}

@Suite(.serialized) @MainActor
 struct GeometryGroupTests {
    @Test func withoutAGroupAViewThatArrivesIsDrawnWhereItEndsUp() {
        let view = Mounted(grouped: false)
        withAnimation(.linear(duration: 1)) { view.probe.move?() }
        _ = view.positions(at: 1)
        let half = view.positions(at: 1.5)
        #expect(half.red == 50)
        #expect(half.blue == 100)
    }

    @Test func inAGroupAViewThatArrivesMovesWithTheGroup() {
        let view = Mounted(grouped: true)
        withAnimation(.linear(duration: 1)) { view.probe.move?() }
        let start = view.positions(at: 1)
        #expect(start.red == 0 && start.blue == 0)
        let half = view.positions(at: 1.5)
        #expect(half.red == 50)
        #expect(half.blue == 50)
        let end = view.positions(at: 2.5)
        #expect(end.red == 100 && end.blue == 100)
    }

    @Test func aGroupChangesNothingWhenItStaysPut() throws {
        let view = Mounted(grouped: true)
        let still = view.positions(at: 0.1)
        #expect(still.red == 0 && still.blue == nil)
        withAnimation(.linear(duration: 1)) { view.probe.move?() }
        _ = view.positions(at: 1)
        withAnimation(.linear(duration: 1)) { view.probe.move?() }
        // On the way back the blue box leaves, so only the red one is followed.
        #expect(view.positions(at: 3).red == 100)
        #expect(view.positions(at: 3.5).red == 50)
    }
}
