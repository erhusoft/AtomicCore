import Testing
@testable import AtomicCore

@Suite("AppearanceAndCompositingTests")
@MainActor
struct AppearanceAndCompositingTests {
    @Test
    func testColorSchemeEnvironment() {
        var env = EnvironmentValues()
        #expect(env.colorScheme == .light)
        #expect(env.colorSchemeContrast == .standard)

        env.colorScheme = .dark
        env.colorSchemeContrast = .increased
        #expect(env.colorScheme == .dark)
        #expect(env.colorSchemeContrast == .increased)
    }

    @Test
    func testControlSizeAndProminence() {
        var env = EnvironmentValues()
        #expect(env.controlSize == .regular)
        #expect(env.prominence == .standard)

        env.controlSize = .mini
        env.prominence = .increased
        #expect(env.controlSize == .mini)
        #expect(env.prominence == .increased)

        #expect(ControlSize.allCases.count == 5)
        #expect(Prominence.allCases.count == 2)
    }

    @Test
    func testBlendModeAndColorRenderingMode() {
        #expect(BlendMode.allCases.contains(.multiply))
        #expect(BlendMode.allCases.contains(.screen))
        #expect(ColorRenderingMode.allCases.count == 3)
    }

    @Test
    func testViewModifiersIntegration() {
        let view = Text("Test")
            .colorScheme(.dark)
            .preferredColorScheme(.dark)
            .controlSize(.small)
            .prominence(.increased)
            .blendMode(.multiply)
            .colorRenderingMode(.linear)

        let _ = view
    }
}
