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

    @Test
    func testForEachCollectionsAndGrouping() {
        let elements = ["Alpha", "Beta", "Gamma"]
        let subviews = ForEachSubviewCollection(elements: elements)
        #expect(subviews.count == 3)
        #expect(subviews[0] == "Alpha")
        #expect(subviews[2] == "Gamma")

        let sections = ForEachSectionCollection(sections: [["A1", "A2"], ["B1"]])
        #expect(sections.count == 2)
        #expect(sections[0].count == 2)
        #expect(sections[1].count == 1)

        let groupElements = GroupElementsOfContent(elements: subviews)
        #expect(groupElements.elements.count == 3)

        let groupSections = GroupSectionsOfContent(sections: sections)
        #expect(groupSections.sections.count == 2)
    }
}
