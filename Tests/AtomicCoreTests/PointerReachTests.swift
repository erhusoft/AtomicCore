import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

/// Which of two views a tap goes to: a gray one behind, and what is in front of it.
@Suite(.serialized) @MainActor
struct PointerReachTests {
    private let red = Color(red: 1, green: 0, blue: 0)

    /// What a tap at `point` of an area of 100 points runs.
    private func tapped<Front: View>(_ x: Double = 50, _ y: Double = 50, @ViewBuilder _ front: (@escaping () -> Void) -> Front) -> String {
        var log = "nothing"
        let front = front { log = "front" }
        let view = ZStack {
            Color(red: 0.5, green: 0.5, blue: 0.5).onTapGesture { log = "behind" }
            front
        }.frame(width: 100, height: 100)
        let host = GraphHost(sharedGraph: Graph())
        func mount<V: View>(_ view: V) {
            host.onInstantiateOutputs = { h in _ = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) } }
        }
        mount(view)
        host.instantiateIfNeeded()
        host.render(at: Time(seconds: 0)) { _ in }
        host.send(.down(LayoutPoint(x: x, y: y), time: 0))
        host.send(.up(LayoutPoint(x: x, y: y), time: 0.05))
        return log
    }

    @Test func whatIsDrawnInFrontTakesTheTapAndDoesNothingWithIt() {
        #expect(tapped { _ in red } == "nothing")
        #expect(tapped { _ in Canvas { _, _ in } } == "nothing")
        #expect(tapped { _ in Color.clear.background(red) } == "nothing")
        #expect(tapped { _ in Color.clear.contentShape(Rectangle()) } == "nothing")
    }

    @Test func whatDrawsNothingThereLetsTheTapThrough() {
        #expect(tapped { _ in Color.clear } == "behind")
        #expect(tapped { _ in red.opacity(0) } == "behind")
        #expect(tapped { _ in red.allowsHitTesting(false) } == "behind")
        #expect(tapped { _ in VStack(spacing: 40) { red; red } } == "behind")
        #expect(tapped { _ in Circle().stroke(red, lineWidth: 4) } == "behind")
        #expect(tapped(2, 2) { _ in Circle().fill(red) } == "behind")
        #expect(tapped(2, 2) { _ in red.contentShape(Circle()) } == "behind")
    }

    @Test func aGestureIsOnlyWhereItsViewDrawsSomething() {
        #expect(tapped { front in VStack(spacing: 40) { red; red }.onTapGesture(perform: front) } == "behind")
        #expect(tapped(50, 10) { front in VStack(spacing: 40) { red; red }.onTapGesture(perform: front) } == "front")
        #expect(tapped { front in Color.clear.contentShape(Rectangle()).onTapGesture(perform: front) } == "front")
        #expect(tapped { front in Color.clear._onPress(perform: front) } == "front")
        #expect(tapped { front in Color.clear._onPress(isOnContent: true, perform: front) } == "behind")
    }

    @Test func whatIsAroundHearsTheTapOfWhatIsInFront() {
        #expect(tapped { front in ZStack { red.onTapGesture {}; red }.onTapGesture(perform: front) } == "front")
        #expect(tapped { front in red.overlay(red).onTapGesture(perform: front) } == "front")
        #expect(tapped { front in red.onTapGesture(perform: front).overlay(red) } == "nothing")
    }

    @Test func whatIsCutOutIsStillThereForThePointer() {
        #expect(tapped { front in red.onTapGesture(perform: front).frame(width: 100).frame(width: 10, alignment: .leading).clipped() }
            == "front")
        #expect(tapped { front in
            red.onTapGesture(perform: front).frame(width: 100).frame(width: 10, alignment: .leading)._clippedContainer()
                .frame(width: 100, alignment: .leading)
        } == "behind")
    }

    @Test func somethingFaintLeavesTheTapToWhatIsBehind() {
        #expect(tapped { front in red.onTapGesture(perform: front).opacity(0.5) } == "behind")
        #expect(tapped { front in red.onTapGesture(perform: front).opacity(0.51) } == "front")
        // What is faint inside of the view that hears it does not matter.
        #expect(tapped { front in red.opacity(0.2).onTapGesture(perform: front) } == "front")
        #expect(tapped { front in ZStack { red; red }._onPress(perform: front).opacity(0.5) } == "behind")
        #expect(tapped { _ in red.opacity(0.5)._onPress {}.disabled(true) } == "nothing")
    }
}
