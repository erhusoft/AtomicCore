import Testing
@testable import AtomicCore

@Suite("VisualEffectsAndGlassTests")
struct VisualEffectsAndGlassTests {
    @Test
    func testForegroundStyleAndEnvironment() {
        var env = EnvironmentValues()
        let style = ForegroundStyle(Color.red)
        env.foregroundStyle = AnyShapeStyle(style)

        let view = Text("Color Test").foregroundStyle(Color.blue)
        let _ = view
    }

    @Test
    func testColorMatrixIdentity() {
        let matrix = ColorMatrix.identity
        #expect(matrix.r0 == 1 && matrix.g1 == 1 && matrix.b2 == 1 && matrix.a3 == 1)
        #expect(matrix.r1 == 0 && matrix.g0 == 0)
    }

    @Test
    func testBlurReplaceTransitionAndGlass() {
        let transition = BlurReplaceTransition(radius: 15)
        #expect(transition.radius == 15)

        let glass = Glass.regular
        #expect(glass.tint == nil)
        #expect(!glass.interactive)

        let customGlass = Glass(tint: .blue, interactive: true)
        #expect(customGlass.tint == .blue)
        #expect(customGlass.interactive)
    }

    @Test
    func testDefaultGlassEffectShapeAndEmptyVisualEffect() {
        let emptyEffect = EmptyVisualEffect()
        #expect(emptyEffect == EmptyVisualEffect())

        let shape = DefaultGlassEffectShape()
        let rect = LayoutRect(origin: .zero, size: LayoutSize(width: 100, height: 100))
        let path = shape.path(in: rect)
        #expect(!path.isEmpty)
    }
}
