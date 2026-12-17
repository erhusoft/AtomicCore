import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Probe {
    var move: (() -> Void)?
}

private struct Boxes: View {
    @State var moved = false
    let probe: Probe
    let transform: (inout Transaction) -> Void

    var body: some View {
        probe.move = { moved.toggle() }
        return VStack(alignment: .leading, spacing: 0) {
            Color(red: 1, green: 0, blue: 0).frame(width: 10, height: 10)
                .offset(x: moved ? 100 : 0)
                .transaction(transform)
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

    init(_ transform: @escaping (inout Transaction) -> Void) {
        let view = Boxes(probe: probe, transform: transform)
        host.onInstantiateOutputs = { [unowned self] h in
            outputs = h.makeRootView(view) { value, inputs in Boxes._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        _ = positions(at: 0)
    }

    func positions(at time: Double) -> [Double] {
        host.render(at: Time(seconds: time + 1)) { _ in }
        let list = outputs?[DisplayListOutputKey.self]?.value.items ?? []
        return animator.items(for: list, animation: host.takeChangeAnimation(), at: time)
            .filter { if case .fillRect? = $0.content { true } else { false } }
            .map(\.frame.x)
    }
}

@Suite(.serialized) struct TransactionModifierTests {
    @Test func aTransactionWithoutAnimationStopsItForWhatIsInside() {
        let view = Mounted { $0.animation = nil }
        withAnimation(.linear(duration: 1)) { view.probe.move?() }
        #expect(view.positions(at: 0) == [100, 0])
        #expect(view.positions(at: 0.5) == [100, 50])
    }

    @Test func aTransactionCanChangeTheAnimation() {
        let view = Mounted { $0.animation = $0.animation == nil ? nil : .linear(duration: 2) }
        withAnimation(.linear(duration: 1)) { view.probe.move?() }
        #expect(view.positions(at: 0) == [0, 0])
        #expect(view.positions(at: 0.5) == [25, 50])
    }

    @Test func leavingTheTransactionAloneKeepsTheAnimation() {
        let view = Mounted { _ in }
        withAnimation(.linear(duration: 1)) { view.probe.move?() }
        #expect(view.positions(at: 0) == [0, 0])
        #expect(view.positions(at: 0.5) == [50, 50])
    }
}
