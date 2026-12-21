import Testing
@_spi(Host) import AtomicCore

@Suite("StateObjectAndTransitionTests")
@MainActor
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
    func testPreferredColorSchemeKey() {
        var scheme = PreferredColorSchemeKey.defaultValue
        PreferredColorSchemeKey.reduce(value: &scheme) { .dark }
        PreferredColorSchemeKey.reduce(value: &scheme) { .light }
        #expect(scheme == .dark)
    }

    @Test
    func testHierarchicalShapeStyleModifier() {
        let modifier = HierarchicalShapeStyleModifier(base: Color.blue, level: 1)
        #expect(modifier.level == 1)
        #expect(modifier.base == Color.blue)
    }
}
