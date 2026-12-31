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
        // Without CoreGraphics there is no outline of a stroke yet, and the tap counts in the whole of its bounds.
        #if canImport(CoreGraphics)
        #expect(tapped { _ in Circle().stroke(red, lineWidth: 4) } == "behind")
        #endif
        #expect(tapped(2, 2) { _ in Circle().fill(red) } == "behind")
        #expect(tapped(2, 2) { _ in red.contentShape(Circle()) } == "behind")
    }

    @Test func whatIsEmptyLeavesTheRestAsItIs() {
        #expect(tapped { front in ZStack { EmptyView().allowsHitTesting(false); red.onTapGesture(perform: front) } } == "front")
        #expect(tapped { front in ZStack { ZStack { ForEach(0..<0) { _ in red } }.allowsHitTesting(false); red.onTapGesture(perform: front) } } == "front")
        #expect(tapped { front in ZStack { VStack {}.contentShape(Rectangle()); red.onTapGesture(perform: front) } } == "front")
        #expect(tapped { front in red.onTapGesture(perform: front).overlay { ZStack {}.allowsHitTesting(false) } } == "front")
        #expect(hovered { front in ZStack { EmptyView().allowsHitTesting(false); red._onHover(perform: front) } } == "front")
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

    /// Who hears that the pointer is in the middle, of a view behind and what is in front.
    private func hovered<Front: View>(@ViewBuilder _ front: (@escaping (LayoutPoint?, Bool) -> Void) -> Front) -> String {
        var heard: [String] = []
        let front = front { point, _ in if point != nil { heard.append("front") } }
        let view = ZStack {
            Color(red: 0.5, green: 0.5, blue: 0.5)._onHover { point, _ in if point != nil { heard.append("behind") } }
            front
        }.frame(width: 100, height: 100)
        let host = GraphHost(sharedGraph: Graph())
        func mount<V: View>(_ view: V) {
            host.onInstantiateOutputs = { h in _ = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) } }
        }
        mount(view)
        host.instantiateIfNeeded()
        host.render(at: Time(seconds: 0)) { _ in }
        _ = host.send(hoverAt: LayoutPoint(x: 50, y: 50))
        return heard.joined(separator: " ")
    }

    @Test func thePointerIsOnlyOverWhatIsInFront() {
        #expect(hovered { _ in Color.clear } == "behind")
        #expect(hovered { _ in red } == "")
        #expect(hovered { _ in red.opacity(0.5) } == "")
        #expect(hovered { _ in red.allowsHitTesting(false) } == "behind")
        #expect(hovered { _ in VStack(spacing: 40) { red; red } } == "behind")
        // What follows the pointer does in all of its frame, whatever it draws.
        #expect(hovered { front in Color.clear._onHover(perform: front) } == "front")
        #expect(hovered { front in ZStack { red._onHover { _, _ in }; red }._onHover(perform: front) } == "front")
    }

    @Test func somethingFaintLeavesTheTapToWhatIsBehind() {
        #expect(tapped { front in red.onTapGesture(perform: front).opacity(0.5) } == "behind")
        #expect(tapped { front in red.onTapGesture(perform: front).opacity(0.51) } == "front")
        // What is faint inside of the view that hears it does not matter.
        #expect(tapped { front in red.opacity(0.2).onTapGesture(perform: front) } == "front")
        #expect(tapped { front in ZStack { red; red }._onPress(perform: front).opacity(0.5) } == "behind")
        #expect(tapped { _ in red.opacity(0.5)._onPress {}.disabled(true) } == "nothing")
    }

    @Test func ofTwoFaintViewsNeitherTakesTheTapUnlessOneIsSeenAFifthBetter() {
        // An opaque view hides the one behind; over it, two that hear the tap.
        func layered(_ back: Double, _ front: Double) -> String {
            tapped { tap in ZStack { red; red.onTapGesture {}.opacity(back); red.onTapGesture(perform: tap).opacity(front) } }
        }
        #expect(layered(0.5, 0.5) == "nothing")
        #expect(layered(0.49, 0.5) == "nothing")
        #expect(layered(0.2, 0.4) == "front")
    }

    @Test
    func walkSkipsSpacePushesForNonSpatialEffectsAndPreservesClips() {
        let ver = DisplayVersion(value: 1)
        var items: [DisplayListItem] = []
        items.append(DisplayListItem(
            frame: LayoutPoint(x: 10, y: 10),
            size: LayoutSize(width: 80, height: 80),
            version: ver,
            identity: 1,
            payload: 0,
            content: .beginClip(cornerRadius: 0, isEllipse: false)
        ))
        for i in 0..<50 {
            items.append(DisplayListItem(
                frame: .zero,
                size: LayoutSize(width: 100, height: 100),
                version: ver,
                identity: UInt32(10 + i),
                payload: 0,
                content: i.isMultiple(of: 2) ? .beginGroup : .beginShadow(radius: 4, x: 0, y: 2, red: 0, green: 0, blue: 0, alpha: 0.2)
            ))
        }
        items.append(DisplayListItem(
            frame: LayoutPoint(x: 20, y: 20),
            size: LayoutSize(width: 30, height: 30),
            version: ver,
            identity: 999,
            payload: 0,
            content: .fillRect(colorRed: 1, colorGreen: 0, colorBlue: 0, colorAlpha: 1)
        ))
        for i in 0...50 {
            items.append(DisplayListItem(
                frame: .zero,
                size: .zero,
                version: ver,
                identity: UInt32(1000 + i),
                payload: 0,
                content: .endEffect
            ))
        }
        items.append(DisplayListItem(
            frame: LayoutPoint(x: 5, y: 5),
            size: LayoutSize(width: 10, height: 10),
            version: ver,
            identity: 2000,
            payload: 0,
            content: .fillRect(colorRed: 0, colorGreen: 1, colorBlue: 0, colorAlpha: 1)
        ))

        var pushes = 0
        var insideClipCount = -1
        var afterClipCount = -1
        walk(items, onSpacePush: { pushes += 1 }) { _, item, space in
            if item.identity == 999 { insideClipCount = space.clips.count }
            if item.identity == 2000 { afterClipCount = space.clips.count }
        }
        #expect(pushes == 1)
        #expect(insideClipCount == 1)
        #expect(afterClipCount == 0)
        #expect(items[0].contentKind == .beginClip)
        #expect(items[1].contentKind == .beginNonSpatialEffect)
        #expect(items[51].contentKind == .frameBoundedDrawn)
    }
}
