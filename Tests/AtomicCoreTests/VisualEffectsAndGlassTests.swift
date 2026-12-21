import Testing
@testable import AtomicCore

@Suite("VisualEffectsAndGlassTests")
@MainActor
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
        let matrix = ColorMatrix()
        #expect(matrix.r1 == 1 && matrix.g2 == 1 && matrix.b3 == 1 && matrix.a4 == 1)
        #expect(matrix.r2 == 0 && matrix.g1 == 0 && matrix.r5 == 0)
    }

    @Test
    func testBlurReplaceTransitionAndGlass() {
        let transition = BlurReplaceTransition(radius: 15)
        #expect(transition.radius == 15)

        let glass = Glass.regular
        #expect(glass.tint == nil)
        #expect(!glass.isInteractive)

        let customGlass = Glass.regular.tint(.blue).interactive()
        #expect(customGlass.tint == .blue)
        #expect(customGlass.isInteractive)
        #expect(Glass.clear != Glass.regular && Glass.identity != Glass.clear)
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
