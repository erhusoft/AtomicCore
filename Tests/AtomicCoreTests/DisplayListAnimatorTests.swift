import Testing
import Foundation
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private func box(_ identity: UInt32, x: Double, width: Double = 10, payload: Int = 1) -> DisplayListItem {
    DisplayListItem(
        frame: LayoutPoint(x: x, y: 0), size: LayoutSize(width: width, height: 10),
        version: DisplayVersion(value: 1), identity: identity, payload: payload,
        content: .fillRect(colorRed: 1, colorGreen: 0, colorBlue: 0, colorAlpha: 1))
}

private final class Probe {
    var set: ((Int) -> Void)?
}

private struct Rows: View {
    @State var step = 0
    let probe: Probe

    var body: some View {
        probe.set = { step = $0 }
        return VStack(spacing: 0) {
            ForEach(step == 0 ? ["a"] : step == 1 ? [] : ["b"], id: \.self) { _ in
                Color(red: 1, green: 0, blue: 0).frame(width: 10, height: 10)
            }
        }
    }
}

private struct ContentTransitionScene: View {
    @State private var value = 10
    let transition: ContentTransition
    let probe: Probe

    var body: some View {
        probe.set = { value = $0 }
        return Text("\(value)").contentTransition(transition)
    }
}

private struct MatchedGeometryScene: View {
    @Namespace private var shared
    @Namespace private var unrelated

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Color.red.frame(width: 40, height: 20)
                .matchedGeometryEffect(id: "sample", in: shared)
            Color.blue.frame(width: 20, height: 10)
                .matchedGeometryEffect(id: "sample", in: shared, isSource: false)
            Color.green.frame(width: 10, height: 10)
                .matchedGeometryEffect(id: "sample", in: unrelated, isSource: false)
        }
    }
}

private struct ReplacedGeometryScene: View {
    @Namespace private var namespace
    @State private var moved = false
    let probe: Probe

    var body: some View {
        probe.set = { moved = $0 != 0 }
        return ZStack {
            if moved {
                Color.blue.frame(width: 20, height: 10)
                    .matchedGeometryEffect(id: "shared", in: namespace).offset(x: 60)
            } else {
                Color.red.frame(width: 20, height: 10)
                    .matchedGeometryEffect(id: "shared", in: namespace)
            }
        }
    }
}

private func drawings<V: View>(of scene: V) -> (GraphHost, () -> [DisplayListItem]) {
    let host = GraphHost(sharedGraph: Graph())
    var outputs: ViewOutputs?
    host.onInstantiateOutputs = { h in
        outputs = h.makeRootView(scene) { value, inputs in V._makeView(view: value, inputs: inputs) }
    }
    host.instantiateIfNeeded()
    var time = 0.0
    return (host, {
        time += 1
        host.render(at: Time(seconds: time)) { _ in }
        return outputs?[DisplayListOutputKey.self]?.value.items ?? []
    })
}

@Suite(.serialized) @MainActor
 struct DisplayListAnimatorTests {
    private let second = Animation.linear(duration: 1)

    @Test func viewTransformComposesScaleRotationAndTranslationAroundItsAnchor() {
        var transform = _ViewTransform()
        transform.anchorX = 0.25
        transform.anchorY = 0.5
        transform.scaleX = 2
        transform.scaleY = 3
        transform.angle = .pi / 2
        transform.tx = 3
        transform.ty = -4
        let matrix = transform.matrix(origin: LayoutPoint(x: 10, y: 20), size: LayoutSize(width: 40, height: 20))

        let anchor = matrix.projected(LayoutPoint(x: 20, y: 30))
        let point = matrix.projected(LayoutPoint(x: 25, y: 30))
        #expect(abs(anchor.x - 23) < 1e-9)
        #expect(abs(anchor.y - 26) < 1e-9)
        #expect(abs(point.x - 23) < 1e-9)
        #expect(abs(point.y - 36) < 1e-9)
    }

    @Test func matchedGeometryCopiesTheSourceFrameWithinItsNamespace() throws {
        let (_, draw) = drawings(of: MatchedGeometryScene())
        let items = draw()
        let transforms = items.compactMap { item -> ProjectionTransform? in
            guard case let .beginTransform(transform)? = item.content else { return nil }
            return transform.matrix(origin: item.frame, size: item.size)
        }
        try #require(transforms.count == 3)
        #expect(transforms[0].isIdentity)
        let movedOrigin = transforms[1].projected(LayoutPoint(x: 40, y: 0))
        let movedCorner = transforms[1].projected(LayoutPoint(x: 60, y: 10))
        #expect(movedOrigin == LayoutPoint(x: 0, y: 0))
        #expect(movedCorner == LayoutPoint(x: 40, y: 20))
        #expect(transforms[2].isIdentity)
        #expect(items.filter { if case .fillRect? = $0.content { true } else { false } }.map(\.frame.x) == [0, 40, 60])
    }

    @Test func matchedGeometryInterpolatesBetweenReplacingViews() throws {
        let probe = Probe()
        let (_, draw) = drawings(of: ReplacedGeometryScene(probe: probe))
        var animator = DisplayListAnimator()
        _ = animator.items(for: draw(), animation: nil, at: 0)
        probe.set?(1)
        let replacement = draw()
        _ = animator.items(for: replacement, animation: second, at: 1)
        let middle = animator.items(for: replacement, animation: nil, at: 1.5)
        let item = try #require(middle.first { $0.frame.x == 60 && $0.matchedGeometry != nil })
        guard case let .beginTransform(transform)? = item.content else {
            Issue.record("The replacement has no geometry transform")
            return
        }
        #expect(transform.matrix(origin: item.frame, size: item.size).projected(LayoutPoint(x: 60, y: 0)).x == 30)
    }

    @Test func contentTransitionControlsTheOldAndNewTextDuringAnimation() throws {
        for transition in [ContentTransition.identity, .opacity, .numericText(value: nil)] {
            let probe = Probe()
            let (_, draw) = drawings(of: ContentTransitionScene(transition: transition, probe: probe))
            var animator = DisplayListAnimator()
            _ = animator.items(for: draw(), animation: nil, at: 0)
            probe.set?(20)
            let next = draw()
            _ = animator.items(for: next, animation: second, at: 1)
            let middle = animator.items(for: next, animation: nil, at: 1.5).compactMap { item -> (String, Double)? in
                if case let .text(text, _, _, _, _, _, _, _, _)? = item.content { return (text, Double(item.frame.y)) }
                return nil
            }
            if transition == .identity {
                #expect(middle.map { $0.0 } == ["20"])
            } else {
                #expect(middle.map { $0.0 } == ["10", "20"])
                let positions = middle.map { $0.1 }
                #expect(positions == (transition == .opacity ? [0, 0] : [-wholePixels(bodyLineHeight) / 2, wholePixels(bodyLineHeight) / 2]))
            }
        }
    }

    @Test func aMoveGoesHalfWayInHalfTheTime() {
        var animator = DisplayListAnimator()
        _ = animator.items(for: [box(1, x: 0)], animation: nil, at: 0)
        #expect(!animator.isAnimating)
        let start = animator.items(for: [box(1, x: 100, width: 30)], animation: second, at: 1)
        #expect(start[0].frame.x == 0)
        #expect(animator.isAnimating)
        let middle = animator.items(for: [box(1, x: 100, width: 30)], animation: nil, at: 1.5)
        #expect(middle[0].frame.x == 50)
        #expect(middle[0].size.width == 20)
        let end = animator.items(for: [box(1, x: 100, width: 30)], animation: nil, at: 2.1)
        #expect(end[0].frame.x == 100)
        #expect(!animator.isAnimating)
    }

    @Test func aChangeWithoutAnimationJumps() {
        var animator = DisplayListAnimator()
        _ = animator.items(for: [box(1, x: 0)], animation: nil, at: 0)
        #expect(animator.items(for: [box(1, x: 100)], animation: nil, at: 1)[0].frame.x == 100)
        #expect(!animator.isAnimating)
    }

    @Test func anInterruptionStartsFromWhereItIs() {
        var animator = DisplayListAnimator()
        _ = animator.items(for: [box(1, x: 0)], animation: nil, at: 0)
        _ = animator.items(for: [box(1, x: 100)], animation: second, at: 0)
        #expect(animator.items(for: [box(1, x: 0)], animation: second, at: 0.5)[0].frame.x == 50)
        #expect(animator.items(for: [box(1, x: 0)], animation: nil, at: 1)[0].frame.x == 25)
        // A jump without animation ends the motion.
        #expect(animator.items(for: [box(1, x: 7)], animation: nil, at: 1.1)[0].frame.x == 7)
        #expect(!animator.isAnimating)
    }

    @Test func itemsOfOneViewAreToldApartAndNewOnesDoNotMove() {
        var animator = DisplayListAnimator()
        _ = animator.items(for: [box(1, x: 0), box(1, x: 20)], animation: nil, at: 0)
        _ = animator.items(for: [box(1, x: 10), box(1, x: 40), box(2, x: 90)], animation: second, at: 0)
        let middle = animator.items(for: [box(1, x: 10), box(1, x: 40), box(2, x: 90)], animation: nil, at: 0.5)
        // The new one fades in where it is, between its opacity markers.
        #expect(middle.filter(\.isDrawing).map(\.frame.x) == [5, 30, 90])
    }

    @Test func aRowThatReusesTheSlotOfAGoneOneDoesNotStartFromIt() {
        let host = GraphHost(sharedGraph: Graph())
        let probe = Probe()
        var outputs: ViewOutputs?
        host.onInstantiateOutputs = { h in
            outputs = h.makeRootView(Rows(probe: probe)) { value, inputs in Rows._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        var frame = 0.0
        func identities() -> [UInt32] {
            frame += 1
            host.render(at: Time(seconds: frame)) { _ in }
            return (outputs?[DisplayListOutputKey.self]?.value.items ?? []).map(\.identity)
        }
        var seen = Set(identities())
        for _ in 0..<5 {
            probe.set?(1)
            _ = identities()
            probe.set?(2)
            let added = identities()
            #expect(seen.isDisjoint(with: added))
            seen.formUnion(added)
            probe.set?(1)
            _ = identities()
            probe.set?(0)
            let again = identities()
            #expect(seen.isDisjoint(with: again))
            seen.formUnion(again)
        }
    }
}
