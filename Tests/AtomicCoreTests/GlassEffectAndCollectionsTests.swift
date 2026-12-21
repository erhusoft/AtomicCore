import Testing
@_spi(Host) import AtomicCore

@Suite("GlassEffectAndCollectionsTests")
@MainActor
struct GlassEffectAndCollectionsTests {

    @Test
    func testGlassEffectContainerAndTransition() {
        let container = GlassEffectContainer(spacing: 8) { Text("A") }
        #expect(container.spacing == 8)

        #expect(GlassEffectTransition.matchedGeometry != GlassEffectTransition.materialize)
        #expect(GlassEffectTransition.identity == .identity)
    }

    @Test
    func testGlassSpacingPreservesOptionalPlatformValues() {
        var container = GlassEffectContainer { Text("A") }
        #expect(container.spacing == nil)

        let spacing: AtomicCore.CGFloat = 7.25
        container.spacing = spacing
        let stored: AtomicCore.CGFloat? = container.spacing
        #expect(stored == spacing)
        #expect(GlassEffectContainer(spacing: spacing) { Text("A") }.spacing == stored)

        container.spacing = nil
        #expect(container.spacing == nil)
    }

    @Test
    func testDebugReplaceableView() {
        let original = Text("Hello")
        let debugView = DebugReplaceableView(content: original, identifier: "debug_1")
        #expect(debugView.identifier == "debug_1")
        #expect(debugView.body != nil)
    }

}
