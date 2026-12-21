import Testing
@_spi(Host) import AtomicCore

@Suite("AnimationAndTransitionTests")
@MainActor
struct AnimationAndTransitionTests {
    @Test
    func testAnyTransitionCombinations() {
        let op = AnyTransition.opacity
        let mv = AnyTransition.move(edge: .top)
        let asym = AnyTransition.asymmetric(insertion: op, removal: mv)
        let comb = op.combined(with: .scale(scale: 0.5))
        let anim = comb.animation(.easeInOut)

        #expect(asym.effect == .asymmetric(insertion: op, removal: mv))
        #expect(comb.effect == .combined(op, .scale(scale: 0.5)))
        #expect(anim.effect == .animated(comb, .easeInOut))
    }

    @Test
    func testVectorArithmeticAndAnimatablePair() {
        var p1 = AnimatablePair(first: 10.0, second: 20.0)
        let p2 = AnimatablePair(first: 5.0, second: 10.0)

        let sum = p1 + p2
        #expect(sum.first == 15.0)
        #expect(sum.second == 30.0)

        p1.scale(by: 2.0)
        #expect(p1.first == 20.0)
        #expect(p1.second == 40.0)
        #expect(p1.magnitudeSquared == 400.0 + 1600.0)
    }

    @Test
    @MainActor
    func testViewTransitionAndAnimationModifiers() {
        let text = Text("Animated Text")
            .transition(.slide)
            .animation(.spring(), value: 42)

        _ = text
    }
}
