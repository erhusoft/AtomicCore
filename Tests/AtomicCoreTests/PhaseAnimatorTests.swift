import Testing
import Foundation
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Probe {
    var set: ((Int) -> Void)?
}

private struct Triggered<Content: View>: View {
    @State var trigger = 0
    let probe: Probe
    let content: (Int) -> Content

    var body: some View {
        probe.set = { trigger = $0 }
        return content(trigger)
    }
}

/// Mounts a view and follows the texts it draws as its tasks change it.
@MainActor private final class Watched {
    let host = GraphHost(sharedGraph: Graph())
    private var outputs: ViewOutputs?
    private var frame = 0.0
    /// Each text drawn, once per change, with the animation of the change.
    private(set) var seen: [(text: String, animation: Animation?)] = []

    init<V: View>(_ view: V) {
        host.onInstantiateOutputs = { [unowned self] h in
            outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        render()
    }

    func render() {
        for _ in 0..<8 {
            frame += 0.1
            host.render(at: Time(seconds: frame)) { _ in }
            guard host.processLifecycle() else { break }
        }
        let animation = host.takeChangeAnimation()
        let text = (outputs?[DisplayListOutputKey.self]?.value.items ?? []).compactMap {
            if case let .text(string, _, _, _, _, _, _, _, _) = $0.content { return string } else { return nil }
        }.joined()
        if seen.last?.text != text { seen.append((text, animation)) }
    }

    /// Renders until `count` texts have been seen, or `seconds` pass, many more than it takes when nothing else is running.
    func watch(until count: Int, seconds: Double = 20) async {
        let end = Date().addingTimeInterval(seconds)
        while seen.count < count, Date() < end {
            try? await Task.sleep(nanoseconds: 5_000_000)
            render()
        }
    }

    /// Renders for `seconds`.
    func watch(for seconds: Double) async {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            try? await Task.sleep(nanoseconds: 5_000_000)
            render()
        }
    }
}

@MainActor @Suite(.serialized) struct PhaseAnimatorTests {
    @Test(.timeLimit(.minutes(1))) func withoutATriggerThePhasesRepeat() async {
        let view = Watched(PhaseAnimator([0, 1, 2]) { phase in Text("p\(phase)") } animation: { _ in
            .linear(duration: 0.05)
        })
        await view.watch(until: 6)
        #expect(view.seen.map(\.text).prefix(6) == ["p0", "p1", "p2", "p0", "p1", "p2"])
    }

    @Test(.timeLimit(.minutes(1))) func eachPhaseIsReachedWithItsOwnAnimation() async {
        let view = Watched(PhaseAnimator([0, 1, 2]) { phase in Text("p\(phase)") } animation: { phase in
            .linear(duration: 0.04 + Double(phase) * 0.01)
        })
        await view.watch(until: 4)
        let animations = view.seen.dropFirst().prefix(3).map(\.animation)
        #expect(animations == [.linear(duration: 0.05), .linear(duration: 0.06), .linear(duration: 0.04)])
    }

    @Test(.timeLimit(.minutes(1))) func aTriggerRunsThePhasesOnceAndComesBackToTheFirst() async {
        let probe = Probe()
        let view = Watched(Triggered(probe: probe) { trigger in
            PhaseAnimator([0, 1, 2], trigger: trigger) { phase in Text("p\(phase)") } animation: { _ in
                .linear(duration: 0.03)
            }
        })
        await view.watch(for: 0.15)
        #expect(view.seen.map(\.text) == ["p0"])
        probe.set?(1)
        await view.watch(until: 4)
        await view.watch(for: 0.15)
        #expect(view.seen.map(\.text) == ["p0", "p1", "p2", "p0"])
    }

    @Test(.timeLimit(.minutes(1))) func theModifierHandsTheViewToItsContent() async {
        let view = Watched(Text("hi").phaseAnimator([false, true]) { content, big in
            HStack(spacing: 0) {
                content
                Text(big ? "!" : ".")
            }
        } animation: { _ in .linear(duration: 0.05) })
        await view.watch(until: 3)
        #expect(view.seen.map(\.text).prefix(3) == ["hi.", "hi!", "hi."])
    }
}
