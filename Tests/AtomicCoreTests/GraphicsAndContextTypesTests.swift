import Testing
@testable import AtomicCore

private enum SampleCustomAlignment: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat {
        10.0
    }
}

@Suite("GraphicsAndContextTypesTests")
@MainActor
struct GraphicsAndContextTypesTests {
    @Test
    func testEventModifiersOptionSet() {
        let mods: EventModifiers = [.shift, .command]
        #expect(mods.contains(.shift))
        #expect(mods.contains(.command))
        #expect(!mods.contains(.option))
        #expect(EventModifiers.all.contains(.capsLock))
        #expect(EventModifiers.all.contains(.numericPad))
    }

    @Test
    func testEllipticalGradient() {
        let grad = EllipticalGradient(colors: [.red, .blue], center: .topLeading)
        #expect(grad.center == .topLeading)
        #expect(grad.startRadiusFraction == 0)
        #expect(grad.endRadiusFraction == 0.5)
    }

    @Test
    func testFillShapeView() {
        let fillView = FillShapeView(shape: Circle(), style: Color.green, fillStyle: FillStyle(), background: EmptyView())
        let _ = fillView
    }

    @Test
    func testAlignmentKeyAndAnimationContext() {
        let key = AlignmentKey(SampleCustomAlignment.self)
        let key2 = AlignmentKey(SampleCustomAlignment.self)
        #expect(key == key2)

        let context = AnimationContext<Double>(isLogicallyComplete: false)
        #expect(!context.isLogicallyComplete)
    }
}
