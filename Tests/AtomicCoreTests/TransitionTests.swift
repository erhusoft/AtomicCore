import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Probe {
    var toggle: (() -> Void)?
}

private struct Appearing: _RemoveGlobalActorIsolation, View {
    @State var shown = false
    let probe: Probe
    let transition: AnyTransition

    var body: some View {
        probe.toggle = { shown.toggle() }
        return VStack(alignment: .leading, spacing: 0) {
            Color(red: 0, green: 1, blue: 0).frame(width: 40, height: 10)
            if shown {
                Color(red: 1, green: 0, blue: 0).frame(width: 40, height: 20).transition(transition)
            }
        }
        .frame(width: 40, height: 100, alignment: .topLeading)
    }
}

/// What is drawn of the box that comes and goes.
private struct Box: Equatable {
    var x: Double
    var y: Double
    var opacity: Double
    var scale: Double
}

private final class Mounted {
    let host = GraphHost(sharedGraph: Graph())
    let probe = Probe()
    var animator = DisplayListAnimator()
    private var outputs: ViewOutputs?

    init(_ transition: AnyTransition, shown: Bool = false) {
        let view = Appearing(probe: probe, transition: transition)
        host.onInstantiateOutputs = { [unowned self] h in
            outputs = h.makeRootView(view) { value, inputs in Appearing._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        _ = box(at: 0)
        if shown {
            probe.toggle?()
            _ = box(at: 0)
        }
    }

    func box(at time: Double) -> Box? {
        host.render(at: Time(seconds: time + 1)) { _ in }
        let list = outputs?[DisplayListOutputKey.self]?.value.items ?? []
        var opacity: [Double] = [1]
        var scale: [Double] = [1]
        for item in animator.items(for: list, animation: host.takeChangeAnimation(), at: time) {
            switch item.content {
            case .beginOpacity(let value)?:
                opacity.append(opacity.last! * value)
                scale.append(scale.last!)
            case .beginScale(let value)?:
                opacity.append(opacity.last!)
                scale.append(scale.last! * value)
            case .beginClip?, .beginShadow?, .beginAnimation?, .beginTransition?:
                opacity.append(opacity.last!)
                scale.append(scale.last!)
            case .endEffect?:
                opacity.removeLast()
                scale.removeLast()
            case .fillRect(1, 0, 0, _)?:
                return Box(x: item.frame.x, y: item.frame.y, opacity: opacity.last!, scale: scale.last!)
            default:
                break
            }
        }
        return nil
    }

    /// Toggles with a linear animation of one second starting at `time`.
    func toggle(at time: Double) -> Box? {
        withAnimation(.linear(duration: 1)) { probe.toggle?() }
        return box(at: time)
    }
}

@Suite(.serialized) @MainActor
 struct TransitionTests {
    @Test func slideComesFromTheLeadingEdgeAndLeavesByTheTrailingOne() {
        let view = Mounted(.slide)
        #expect(view.toggle(at: 0) == Box(x: -40, y: 10, opacity: 1, scale: 1))
        #expect(view.box(at: 0.5) == Box(x: -20, y: 10, opacity: 1, scale: 1))
        #expect(view.box(at: 1) == Box(x: 0, y: 10, opacity: 1, scale: 1))
        #expect(view.toggle(at: 2) == Box(x: 0, y: 10, opacity: 1, scale: 1))
        #expect(view.box(at: 2.5) == Box(x: 20, y: 10, opacity: 1, scale: 1))
        #expect(view.box(at: 3) == nil)
        #expect(!view.animator.isAnimating)
    }

    @Test func movingFromAnEdgeUsesTheSizeOfTheView() {
        let view = Mounted(.move(edge: .bottom))
        _ = view.toggle(at: 0)
        #expect(view.box(at: 0.5) == Box(x: 0, y: 20, opacity: 1, scale: 1))
    }

    @Test func transitionsCombineAndDifferOnTheWayOut() {
        let view = Mounted(.asymmetric(insertion: .scale.combined(with: .opacity), removal: .move(edge: .top)))
        _ = view.toggle(at: 0)
        #expect(view.box(at: 0.5) == Box(x: 0, y: 10, opacity: 0.5, scale: 0.5))
        _ = view.box(at: 1)
        _ = view.toggle(at: 2)
        #expect(view.box(at: 2.5) == Box(x: 0, y: 0, opacity: 1, scale: 1))
    }

    @Test func identityDoesNothingAndNoAnimationMeansNoTransition() {
        let still = Mounted(.identity)
        #expect(still.toggle(at: 0) == Box(x: 0, y: 10, opacity: 1, scale: 1))
        #expect(still.toggle(at: 1) == nil)
        let slide = Mounted(.slide)
        slide.probe.toggle?()
        #expect(slide.box(at: 0) == Box(x: 0, y: 10, opacity: 1, scale: 1))
        #expect(!slide.animator.isAnimating)
    }

    @Test func aTransitionCanBringItsOwnAnimation() {
        let view = Mounted(.slide.animation(.linear(duration: 2)))
        view.probe.toggle?()
        _ = view.box(at: 0)
        #expect(view.box(at: 1) == Box(x: -20, y: 10, opacity: 1, scale: 1))
    }
}
