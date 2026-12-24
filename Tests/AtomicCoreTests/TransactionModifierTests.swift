import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Probe {
    var move: (() -> Void)?
}

private struct Boxes: _RemoveGlobalActorIsolation, View {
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
        return animator.items(for: list, transaction: host.takeChangeTransaction(), at: time)
            .filter { if case .fillRect? = $0.content { true } else { false } }
            .map { Double($0.frame.x) }
    }
}

/// Whether a change is to go faster.
private struct Hurried: TransactionKey {
    static let defaultValue = false
}

extension Transaction {
    fileprivate var hurried: Bool {
        get { self[Hurried.self] }
        set { self[Hurried.self] = newValue }
    }
}

@Suite(.serialized) @MainActor
 struct TransactionModifierTests {
    @Test func completionsRunOnceTheAnimationIsDone() {
        let view = Mounted { _ in }
        var done = 0
        withAnimation(.linear(duration: 1), completionCriteria: .removed) { view.probe.move?() } completion: { done += 1 }
        _ = view.positions(at: 0)
        _ = view.positions(at: 0.5)
        #expect(done == 0)
        #expect(view.positions(at: 1) == [100, 100])
        #expect(done == 1)
        _ = view.positions(at: 2)
        #expect(done == 1)

        // Without an animation it is done at once.
        var transaction = Transaction()
        transaction.addAnimationCompletion { done += 1 }
        withTransaction(transaction) { view.probe.move?() }
        _ = view.positions(at: 3)
        #expect(done == 2)
    }

    @Test func valuesOfTransactionKeysReachTheViewsThatChange() {
        let hurry: (inout Transaction) -> Void = { if $0.hurried { $0.animation = .linear(duration: 0.5) } }
        let hurried = Mounted(hurry)
        withAnimation(.linear(duration: 1)) { withTransaction(\.hurried, true) { hurried.probe.move?() } }
        #expect(hurried.positions(at: 0) == [0, 0])
        #expect(hurried.positions(at: 0.5) == [100, 50])
        let calm = Mounted(hurry)
        withAnimation(.linear(duration: 1)) { calm.probe.move?() }
        _ = calm.positions(at: 0)
        #expect(calm.positions(at: 0.5) == [50, 50])

        var one = Transaction()
        var two = one
        one.hurried = true
        #expect(!two.hurried && one != two)
        two.hurried = true
        #expect(one == two)
    }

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
