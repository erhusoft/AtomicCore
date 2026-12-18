import Testing
@_spi(Host) import AtomicCore

@Suite("GlassEffectAndCollectionsTests")
struct GlassEffectAndCollectionsTests {

    @Test
    func testGlassEffectContainerAndTransition() {
        let container = GlassEffectContainer(spacing: 8) { Text("A") }
        #expect(container.spacing == 8)

        #expect(GlassEffectTransition.matchedGeometry != GlassEffectTransition.materialize)
        #expect(GlassEffectTransition.identity == .identity)
    }

    @Test
    func testDebugReplaceableView() {
        let original = Text("Hello")
        let debugView = DebugReplaceableView(content: original, identifier: "debug_1")
        #expect(debugView.identifier == "debug_1")
        #expect(debugView.body != nil)
    }

}
