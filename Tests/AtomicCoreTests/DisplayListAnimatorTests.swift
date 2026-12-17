import Testing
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

@Suite(.serialized) struct DisplayListAnimatorTests {
    private let second = Animation.linear(duration: 1)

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
