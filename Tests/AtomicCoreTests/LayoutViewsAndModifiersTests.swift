import Testing
@_spi(Host) @testable import AtomicCore
import AtomicGraph

@Suite("LayoutViewsAndModifiersTests")
@MainActor
struct LayoutViewsAndModifiersTests {
    struct TestColorView: View {
        var colorId: Int
        var body: Never {
            fatalError("leaf")
        }

        nonisolated static func _makeView(
            view: _GraphValue<TestColorView>,
            inputs: _ViewInputs
        ) -> _ViewOutputs {
            _ViewOutputs()
        }
    }

    @Test
    func vStackConstructionAndGraphOutputs() {
        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)
        let vstack = VStack(alignment: .leading, spacing: 8) {
            TestColorView(colorId: 1)
            TestColorView(colorId: 2)
        }
        #expect(vstack.alignment == .leading)
        #expect(vstack.spacing == 8)

        var capturedOutputs: ViewOutputs?
        host.onInstantiateOutputs = { h in
            capturedOutputs = h.makeRootView(vstack) { value, inputs in
                VStack<TupleView<(TestColorView, TestColorView)>>._makeView(view: value, inputs: inputs)
            }
        }
        host.instantiateIfNeeded()
        #expect(capturedOutputs != nil)
        #expect(capturedOutputs?[LayoutOutputKey.self] != nil)
    }

    @Test
    func hStackAndZStackConstruction() {
        let hstack = HStack(alignment: .bottom, spacing: 12) {
            Spacer(minLength: 10)
            TestColorView(colorId: 3)
        }
        #expect(hstack.alignment == .bottom)
        #expect(hstack.spacing == 12)

        let zstack = ZStack(alignment: .topTrailing) {
            TestColorView(colorId: 4)
            Spacer()
        }
        #expect(zstack.alignment == .topTrailing)
    }

    @Test
    func frameModifiersProduceModifiedContent() {
        let view = TestColorView(colorId: 5)
            .frame(width: 100, height: 200, alignment: .topLeading)

        #expect(view.modifier.width == 100)
        #expect(view.modifier.height == 200)
        #expect(view.modifier.alignment == .topLeading)

        let flexView = TestColorView(colorId: 6)
            .frame(minWidth: 10, maxWidth: 50, minHeight: 20, maxHeight: 80)

        #expect(flexView.modifier.minWidth == 10)
        #expect(flexView.modifier.maxWidth == 50)
        #expect(flexView.modifier.minHeight == 20)
        #expect(flexView.modifier.maxHeight == 80)
    }

    @Test
    func paddingModifiers() {
        let view1 = TestColorView(colorId: 7).padding(10)
        #expect(view1.modifier.edges == .all)
        #expect(view1.modifier.insets?.top == 10)
        #expect(view1.modifier.insets?.leading == 10)
        #expect(view1.modifier.insets?.bottom == 10)
        #expect(view1.modifier.insets?.trailing == 10)

        let insets = EdgeInsets(top: 5, leading: 10, bottom: 15, trailing: 20)
        let view2 = TestColorView(colorId: 8).padding(insets)
        #expect(view2.modifier.insets == insets)
        #expect(view2.modifier.insets?.layoutInsets.horizontal == 30)
        #expect(view2.modifier.insets?.layoutInsets.vertical == 20)

        let view3 = TestColorView(colorId: 9).padding(.horizontal, 25)
        #expect(view3.modifier.edges == .horizontal)
        #expect(view3.modifier.insets?.leading == 25)
        #expect(view3.modifier.insets?.trailing == 25)
        #expect(view3.modifier.insets?.top == 0)
        #expect(view3.modifier.insets?.bottom == 0)
    }

    struct CustomPrefKey: PreferenceKey {
        static var defaultValue: Int { 0 }
        static func reduce(value: inout Int, nextValue: () -> Int) {
            value += nextValue()
        }
    }

    @Test
    func environmentPreferenceAndAnimationModifiers() {
        let view = TestColorView(colorId: 10)
            .preference(key: CustomPrefKey.self, value: 42)
            .animation(.linear(duration: 0.5))

        #expect(view.modifier.animation?.duration == 0.5)
        #expect(view.content.modifier.value == 42)
    }
}
