import Testing
@_spi(Host) import AtomicCore

@Suite("GestureDeclarationTests")
@MainActor
struct GestureDeclarationTests {
    @Test
    func testTapGestureAndCombinators() {
        let tap1 = TapGesture(count: 1)
        #expect(tap1.count == 1)

        let tap2 = TapGesture(count: 2)
        let sim = tap1.simultaneously(with: tap2)
        #expect(sim.first.count == 1)
        #expect(sim.second.count == 2)

        let ex = tap1.exclusively(before: tap2)
        #expect(ex.first.count == 1)
        #expect(ex.second.count == 2)

        let mapped = tap1.map { _ in "hello" }
        let changed = mapped.onChanged { _ in }
        #expect(changed.gesture.transform(()) == "hello")

        let ended = tap1.onEnded { _ in }
        #expect(ended.gesture.count == 1)

        let anyG = AnyGesture(tap1)
        _ = anyG
    }

    @Test
    func testGestureMask() {
        #expect(GestureMask.all.contains(.gesture))
        #expect(GestureMask.all.contains(.subviews))
        #expect(GestureMask.none.isEmpty)
        #expect(GestureMask.gesture.rawValue == 1)
        #expect(GestureMask.subviews.rawValue == 2)
    }

    @Test
    @MainActor
    func testViewGestureModifiers() {
        let text = Text("Clickable")
        let withTap = text.onTapGesture {
            // Tap action
        }
        _ = withTap

        let withGesture = text.gesture(TapGesture(), including: .gesture)
        #expect(withGesture.modifier.mask == .gesture)
    }
}
