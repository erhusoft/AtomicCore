import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Probe {
    var move: (() -> Void)?
    var other: (() -> Void)?
}

private struct Boxes: _RemoveGlobalActorIsolation, View {
    @State var moved = false
    @State var count = 0
    let probe: Probe
    let inner: Animation?

    var body: some View {
        probe.move = { moved.toggle() }
        probe.other = { count += 1 }
        return VStack(alignment: .leading, spacing: 0) {
            Color(red: 1, green: 0, blue: 0).frame(width: 10, height: 10)
                .offset(x: moved ? 100 : Double(count))
                .animation(inner, value: moved)
            Color(red: 0, green: 1, blue: 0).frame(width: 10, height: 10)
                .offset(x: moved ? 100 : 0)
        }
    }
}

private final class Mounted {
    let host = GraphHost(sharedGraph: Graph())
    let probe = Probe()
    var animator = DisplayListAnimator()
    private var outputs: ViewOutputs?

    init(_ animation: Animation?) {
        let view = Boxes(probe: probe, inner: animation)
        host.onInstantiateOutputs = { [unowned self] h in
            outputs = h.makeRootView(view) { value, inputs in Boxes._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        _ = positions(at: 0)
    }

    /// The x of each colored box, as drawn at `time`.
    func positions(at time: Double) -> [Double] {
        host.render(at: Time(seconds: time + 1)) { _ in }
        let list = outputs?[DisplayListOutputKey.self]?.value.items ?? []
        return animator.items(for: list, animation: host.takeChangeAnimation(), at: time)
            .filter { if case .fillRect? = $0.content { true } else { false } }
            .map { Double($0.frame.x) }
    }
}

@Suite(.serialized) @MainActor
 struct ValueAnimationTests {
    @Test func onlyWhatIsInsideAnimatesWhenItsValueChanges() {
        let view = Mounted(.linear(duration: 1))
        view.probe.move?()
        #expect(view.positions(at: 0) == [0, 100])
        #expect(view.positions(at: 0.5) == [50, 100])
        #expect(view.positions(at: 1) == [100, 100])
    }

    @Test func aChangeOfAnotherValueDoesNotAnimate() {
        let view = Mounted(.linear(duration: 1))
        view.probe.other?()
        #expect(view.positions(at: 0) == [1, 0])
    }

    @Test func itReplacesTheAnimationOfTheTransaction() {
        let view = Mounted(nil)
        withAnimation(.linear(duration: 1)) { view.probe.move?() }
        #expect(view.positions(at: 0) == [100, 0])
        #expect(view.positions(at: 0.5) == [100, 50])
    }
}
