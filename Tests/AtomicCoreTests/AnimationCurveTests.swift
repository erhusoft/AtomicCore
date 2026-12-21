import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

/// How far an animation of one second has gone from 0 to 1 at `time`.
private func progress(_ animation: Animation, _ time: Double) -> Double {
    animation.evaluate(from: 0, to: 1, initialVelocity: 0, time: time).value
}

private struct Switch: View {
    @State var on = false

    var body: some View {
        Text(on ? "on" : "off").onTapGesture { withAnimation(.linear(duration: 2)) { on.toggle() } }
    }
}

private struct Plain: View {
    @State var on = false

    var body: some View {
        Text(on ? "on" : "off").onTapGesture { on.toggle() }
    }
}

private func animationAfterTapping<V: View>(_ view: V) -> (Animation?, Animation?) {
    let host = GraphHost(sharedGraph: Graph())
    var outputs: ViewOutputs?
    host.onInstantiateOutputs = { h in
        outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
    }
    host.instantiateIfNeeded()
    func render() {
        host.render(at: Time(seconds: 1)) { _ in }
        _ = outputs?[DisplayListOutputKey.self]?.value
    }
    render()
    host.send(.down(LayoutPoint(x: 2, y: 2), time: 0))
    host.send(.up(LayoutPoint(x: 2, y: 2), time: 0.1))
    render()
    return (host.takeChangeAnimation(), host.takeChangeAnimation())
}

@Suite(.serialized) @MainActor
 struct AnimationCurveTests {
    @Test func theEaseCurvesAreBezierCurves() {
        // Cubic bezier (0.42, 0, 0.58, 1) and its one-sided versions, at a quarter of the time.
        #expect(abs(progress(.easeInOut(duration: 1), 0.25) - 0.1292) < 0.001)
        #expect(abs(progress(.easeIn(duration: 1), 0.25) - 0.0935) < 0.001)
        #expect(abs(progress(.easeOut(duration: 1), 0.25) - 0.3781) < 0.001)
        #expect(abs(progress(.easeInOut(duration: 1), 0.5) - 0.5) < 0.001)
        #expect(progress(.easeInOut(duration: 1), 1) == 1)
    }

    @Test func aTimingCurveFollowsItsControlPoints() {
        #expect(abs(progress(.timingCurve(0, 0, 1, 1, duration: 1), 0.3) - 0.3) < 0.001)
        #expect(abs(progress(.timingCurve(0.25, 0.1, 0.25, 1, duration: 1), 0.5) - 0.8024) < 0.001)
    }

    @Test func aSpringUsesItsResponseAndDamping() {
        let slow = Animation.spring(response: 1, dampingFraction: 1)
        let fast = Animation.spring(response: 0.25, dampingFraction: 1)
        #expect(progress(fast, 0.2) > progress(slow, 0.2) + 0.3)
        #expect(slow == .spring(Spring(response: 1, dampingRatio: 1)))
    }

    @Test func theAnimationOfAWriteReachesTheHostOnce() {
        let animated = animationAfterTapping(Switch())
        #expect(animated.0 == .linear(duration: 2))
        #expect(animated.1 == nil)
        #expect(animationAfterTapping(Plain()).0 == nil)
    }
}
