import Testing
@_spi(Host) import SAGCore

@Suite("StateObjectAndTransitionTests")
struct StateObjectAndTransitionTests {

    final class TestModel {
        var value: Int
        init(value: Int) { self.value = value }
    }

    @Test
    func testStateObjectInstantiation() {
        struct TestView: View {
            @StateObject var model = TestModel(value: 99)

            var body: some View {
                Text("Value: \(model.value)")
            }
        }

        let view = TestView()
        #expect(view.model.value == 99)
        view.model.value = 101
        #expect(view.model.value == 101)

        let projected = view.$model
        #expect(projected.wrappedValue.value == 101)
    }

    @Test
    func testSlideTransition() {
        let slide = SlideTransition()
        #expect(slide.edge == .leading)

        let customSlide = SlideTransition(edge: .trailing)
        #expect(customSlide.edge == .trailing)
        #expect(customSlide != slide)
    }

    @Test
    func testSubviewProxy() {
        let subview = Subview(id: 1, size: LayoutSize(width: 50, height: 20))
        #expect(subview.id == 1)
        #expect(subview.size.width == 50)
        #expect(subview.size.height == 20)
    }

    @Test
    func testPreferredColorSchemeKey() {
        var env = EnvironmentValues()
        #expect(env[PreferredColorSchemeKey.self] == nil)
        env[PreferredColorSchemeKey.self] = .dark
        #expect(env[PreferredColorSchemeKey.self] == .dark)
    }

    @Test
    func testHierarchicalShapeStyleModifier() {
        let modifier = HierarchicalShapeStyleModifier(style: .secondary)
        #expect(modifier.style.level == .secondary)

        let view = Text("Styled Text").modifier(modifier)
        #expect(view != nil)
    }
}
