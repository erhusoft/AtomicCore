import Testing
import Foundation
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Probe {
    var toggle: (() -> Void)?
}

/// A box that comes and goes with `transition`, below a box that stays.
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
    var opacity = 1.0
    var scale = 1.0
    var blur = 0.0
}

/// The box with its opacity to a thousandth.
private func rounded(_ box: Box) -> Box {
    var box = box
    box.opacity = (box.opacity * 1000).rounded() / 1000
    return box
}

private final class Mounted {
    let host = GraphHost(sharedGraph: Graph())
    let probe = Probe()
    var animator = DisplayListAnimator()
    private var outputs: ViewOutputs?

    init(_ transition: AnyTransition) {
        let view = Appearing(probe: probe, transition: transition)
        host.onInstantiateOutputs = { [unowned self] h in
            outputs = h.makeRootView(view) { value, inputs in Appearing._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        _ = box(at: 0)
    }

    func box(at time: Double) -> Box? {
        host.render(at: Time(seconds: time + 1)) { _ in }
        let list = outputs?[DisplayListOutputKey.self]?.value.items ?? []
        var stack = [Box(x: 0, y: 0)]
        for item in animator.items(for: list, animation: host.takeChangeAnimation(), at: time) {
            var top = stack.last!
            switch item.content {
            case .beginOpacity(let value)?:
                top.opacity *= value
                stack.append(top)
            case .beginScale(let value)?:
                top.scale *= value
                stack.append(top)
            case .beginBlur(let radius, _)?:
                top.blur += radius
                stack.append(top)
            case .beginClip?, .beginShadow?, .beginAnimation?, .beginTransition?, .beginTransform?:
                stack.append(top)
            case .endEffect?:
                stack.removeLast()
            case .fillRect(1, 0, 0, _)?:
                top.x = item.frame.x
                top.y = item.frame.y
                return top
            default:
                break
            }
        }
        return nil
    }

    func toggle(at time: Double, with animation: Animation = .linear(duration: 1)) -> Box? {
        withAnimation(animation) { probe.toggle?() }
        return box(at: time)
    }
}

/// Fades to a fifth and moves in from above, out below.
private struct Drop: Transition {
    func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .opacity(phase.isIdentity ? 1 : 0.2)
            .offset(y: phase.isIdentity ? 0 : phase == .willAppear ? -40 : 40)
    }
}

/// Reaches its value at a constant pace over two seconds.
private struct TwoSeconds: CustomAnimation {
    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        guard time < 2 else { return nil }
        context.state[Calls.self] += 1
        return value.scaled(by: time / 2)
    }
}

private struct Calls: AnimationStateKey {
    static let defaultValue = 0
}

/// A hand of a clock, from the middle of its frame, as long as half its width.
private struct Hand: Shape {
    var angle: Float
    var length: Double

    var animatableData: AnimatablePair<Float, Double> {
        get { AnimatablePair(first: angle, second: length) }
        set { (angle, length) = (newValue.first, newValue.second) }
    }

    func path(in rect: LayoutRect) -> Path {
        var path = Path()
        let center = LayoutPoint(x: rect.midX, y: rect.midY)
        path.move(to: center)
        path.addLine(to: LayoutPoint(x: center.x + cos(Double(angle)) * length * rect.width / 2,
                                     y: center.y + sin(Double(angle)) * length * rect.width / 2))
        return path
    }
}

/// The same hand with its data as a pack of values.
private struct PackedHand: Shape {
    var angle: Double

    var animatableData: AnimatableValues<Double, Double> {
        get { AnimatableValues(angle, 0) }
        set { angle = newValue.value.0 }
    }

    func path(in rect: LayoutRect) -> Path {
        Hand(angle: Float(angle), length: 1).path(in: rect)
    }
}

private final class ClockProbe {
    var turn: (() -> Void)?
}

private struct Clock<S: Shape>: _RemoveGlobalActorIsolation, View {
    @State var turned = false
    let probe: ClockProbe
    let shape: (Bool) -> S

    var body: some View {
        probe.turn = { turned.toggle() }
        return shape(turned).stroke(Color(red: 0, green: 0, blue: 1), lineWidth: 1).frame(width: 100, height: 100)
    }
}

/// Where the tip of the hand is drawn at each time.
private final class MountedClock<S: Shape> {
    let host = GraphHost(sharedGraph: Graph())
    let probe = ClockProbe()
    var animator = DisplayListAnimator()
    private var outputs: ViewOutputs?

    init(_ shape: @escaping (Bool) -> S) {
        let view = Clock(probe: probe, shape: shape)
        host.onInstantiateOutputs = { [unowned self] h in
            outputs = h.makeRootView(view) { value, inputs in Clock<S>._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        _ = tip(at: 0)
    }

    func tip(at time: Double) -> LayoutPoint? {
        host.render(at: Time(seconds: time + 1)) { _ in }
        let list = outputs?[DisplayListOutputKey.self]?.value.items ?? []
        for item in animator.items(for: list, animation: host.takeChangeAnimation(), at: time) {
            if case let .path(_, _, _, _, _, _, _, elements)? = item.content,
               case let .line(to: point)? = elements.last {
                return LayoutPoint(x: (point.x * 1000).rounded() / 1000, y: (point.y * 1000).rounded() / 1000)
            }
        }
        return nil
    }
}

@Suite(.serialized) @MainActor
 struct AnimationInViewsTests {
    @Test func transitionTypesComeAndGoAsTheirBodiesSay() {
        let opacity = Mounted(AnyTransition(OpacityTransition()))
        _ = opacity.toggle(at: 0)
        #expect(opacity.box(at: 0.5) == Box(x: 0, y: 10, opacity: 0.5))

        let move = Mounted(AnyTransition(MoveTransition(edge: .bottom)))
        _ = move.toggle(at: 0)
        #expect(move.box(at: 0.5) == Box(x: 0, y: 20))

        let slide = Mounted(AnyTransition(SlideTransition()))
        _ = slide.toggle(at: 0)
        #expect(slide.box(at: 0.5) == Box(x: -20, y: 10))
        _ = slide.box(at: 1)
        _ = slide.toggle(at: 2)
        #expect(slide.box(at: 2.5) == Box(x: 20, y: 10))

        let push = Mounted(AnyTransition(PushTransition(edge: .trailing)))
        _ = push.toggle(at: 0)
        #expect(push.box(at: 0.5) == Box(x: 20, y: 10, opacity: 0.5))
        _ = push.box(at: 1)
        _ = push.toggle(at: 2)
        #expect(push.box(at: 2.5) == Box(x: -20, y: 10, opacity: 0.5))

        let scale = Mounted(AnyTransition(ScaleTransition(0.5)))
        _ = scale.toggle(at: 0)
        #expect(scale.box(at: 0.5) == Box(x: 0, y: 10, scale: 0.75))

        let offset = Mounted(AnyTransition(OffsetTransition(x: 30, y: -10)))
        _ = offset.toggle(at: 0)
        #expect(offset.box(at: 0.5) == Box(x: 15, y: 5))

        let blur = Mounted(AnyTransition(BlurReplaceTransition(radius: 10)))
        _ = blur.toggle(at: 0)
        #expect(blur.box(at: 0.5) == Box(x: 0, y: 10, opacity: 0.5, scale: 0.95, blur: 5))

        let asymmetric = Mounted(AnyTransition(AsymmetricTransition(insertion: .opacity, removal: .slide)))
        _ = asymmetric.toggle(at: 0)
        #expect(asymmetric.box(at: 0.5) == Box(x: 0, y: 10, opacity: 0.5))
        _ = asymmetric.box(at: 1)
        _ = asymmetric.toggle(at: 2)
        #expect(asymmetric.box(at: 2.5) == Box(x: 20, y: 10))

        let identity = Mounted(AnyTransition(IdentityTransition()))
        #expect(identity.toggle(at: 0) == Box(x: 0, y: 10))
    }

    @MainActor @Test func aTransitionOfOneselfUsesItsPhases() {
        let view = Mounted(AnyTransition(Drop()))
        _ = view.toggle(at: 0)
        #expect(view.box(at: 0.5).map(rounded) == Box(x: 0, y: -10, opacity: 0.6))
        _ = view.box(at: 1)
        _ = view.toggle(at: 2)
        #expect(view.box(at: 2.5).map(rounded) == Box(x: 0, y: 30, opacity: 0.6))
        #expect(view.box(at: 3) == nil)
        // The modifier takes transition types too.
        let modified = Color(red: 1, green: 0, blue: 0).transition(.push(from: .top))
        #expect(modified.modifier.transition == AnyTransition(PushTransition(edge: .top)))
        #expect(Drop.properties == TransitionProperties())
    }

    @Test func customAnimationsAndUnitCurvesPaceTheChange() {
        let custom = Mounted(AnyTransition(OpacityTransition()))
        let twoSeconds = Animation(TwoSeconds())
        #expect(abs(twoSeconds.duration - 2) < 0.05)
        _ = custom.toggle(at: 0, with: twoSeconds)
        #expect(custom.box(at: 1) == Box(x: 0, y: 10, opacity: 0.5))
        #expect(custom.box(at: 2)?.opacity == 1)

        let curved = Mounted(AnyTransition(OpacityTransition()))
        _ = curved.toggle(at: 0, with: .timingCurve(.easeIn, duration: 1))
        let opacity = curved.box(at: 0.5)?.opacity ?? 0
        #expect(abs(opacity - UnitCurve.easeIn.value(at: 0.5)) < 1e-9)
        #expect(opacity < 0.4)

        var context = AnimationContext<Double>(state: AnimationState(value: 1))
        _ = TwoSeconds().animate(value: 1.0, time: 0.5, context: &context)
        _ = TwoSeconds().animate(value: 1.0, time: 0.5, context: &context)
        #expect(context.state[Calls.self] == 2)
    }

    @Test func unitCurvesFollowTheirControlPoints() {
        // The standard ease-in of CSS, (0.42, 0) and (1, 1), is a third of the way at about 0.315 of the time.
        #expect(abs(UnitCurve.easeIn.value(at: 0.5) - 0.3153) < 1e-3)
        #expect(abs(UnitCurve.easeOut.value(at: 0.5) - 0.6847) < 1e-3)
        #expect(abs(UnitCurve.easeInOut.value(at: 0.5) - 0.5) < 1e-9)
        #expect(abs(UnitCurve.circularEaseIn.value(at: 0.6) - 0.2) < 1e-9)
        #expect(abs(UnitCurve.circularEaseOut.value(at: 0.4) - 0.8) < 1e-9)
        let inverse = UnitCurve.easeIn.inverse
        #expect(abs(inverse.value(at: UnitCurve.easeIn.value(at: 0.3)) - 0.3) < 1e-6)
        #expect(abs(UnitCurve.linear.velocity(at: 0.5) - 1) < 1e-6)
        #expect(UnitCurve.easeIn.velocity(at: 0.1) < UnitCurve.easeIn.velocity(at: 0.9))
    }

    @Test func shapesAnimateTheirDataRatherThanTheirPoints() {
        let clock = MountedClock { turned in Hand(angle: turned ? .pi : 0, length: turned ? 0.5 : 1) }
        #expect(clock.tip(at: 0) == LayoutPoint(x: 100, y: 50))
        withAnimation(.linear(duration: 1)) { clock.probe.turn?() }
        _ = clock.tip(at: 0)
        // Halfway the hand points down, at three quarters of its length: its points would have met at the middle.
        #expect(clock.tip(at: 0.5) == LayoutPoint(x: 50, y: 87.5))
        #expect(clock.tip(at: 1) == LayoutPoint(x: 25, y: 50))

        let packed = MountedClock { turned in PackedHand(angle: turned ? .pi : 0) }
        withAnimation(.linear(duration: 1)) { packed.probe.turn?() }
        _ = packed.tip(at: 0)
        #expect(packed.tip(at: 0.5) == LayoutPoint(x: 50, y: 100))
    }

    @Test func visualEffectsUseWhereTheViewIsDrawn() {
        let view = VStack(spacing: 0) {
            Color(red: 0, green: 1, blue: 0).frame(width: 40, height: 30)
            Color(red: 1, green: 0, blue: 0).frame(width: 40, height: 20)
                .visualEffect { effect, proxy in
                    effect
                        .offset(x: proxy.size.width / 4, y: proxy.frame(in: CoordinateSpace.global).origin.y)
                        .scaleEffect(CGSize(width: 2, height: 0.5), anchor: .bottomTrailing)
                        .opacity(0.5)
                        .blur(radius: 2)
                }
        }
        let host = GraphHost(sharedGraph: Graph())
        var outputs: ViewOutputs?
        host.onInstantiateOutputs = { h in
            outputs = h.makeRootView(view) { value, inputs in type(of: view)._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        host.render(at: Time(seconds: 0)) { _ in }
        let items = withExtendedLifetime(host) { outputs?[DisplayListOutputKey.self]?.value.items ?? [] }
        let red = items.first { if case .fillRect(1, 0, 0, _)? = $0.content { true } else { false } }
        // Drawn a quarter of its width to the right, and as far down again as it is from the top.
        #expect(red?.frame == LayoutPoint(x: 10, y: 60))
        let transform = items.compactMap { item -> _ViewTransform? in
            if case let .beginTransform(value)? = item.content { return value }
            return nil
        }.first
        #expect(transform?.scaleX == 2)
        #expect(transform?.scaleY == 0.5)
        #expect(transform?.anchorX == 1)
        #expect(transform?.anchorY == 1)
        #expect(items.contains { $0.content == .beginOpacity(0.5) })
        #expect(items.contains { $0.content == .beginBlur(radius: 2, isOpaque: false) })
    }
}
