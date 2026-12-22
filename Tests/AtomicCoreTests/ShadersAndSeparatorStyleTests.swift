import Testing
import Foundation
@testable import AtomicCore

@Suite("Shaders and Separator Shape Style Tests")
@MainActor
struct ShadersAndSeparatorStyleTests {
    @Test("SeparatorShapeStyle conforms to ShapeStyle and equality")
    func testSeparatorShapeStyle() {
        let sep1 = SeparatorShapeStyle()
        let sep2 = SeparatorShapeStyle.separator
        #expect(sep1 == sep2)

        let resolved = sep1._resolve(in: EnvironmentValues())
        #expect(resolved == Color(white: 0, opacity: 25.0 / 255))
    }

    @Test("ShaderLibrary default and bundles")
    func testShaderLibrary() {
        let defaultLib = ShaderLibrary.default
        let bundleLib = ShaderLibrary.bundle(.main)
        #expect(defaultLib != bundleLib)

        // Dynamic member lookup on default library static subscript
        let fnStatic = ShaderLibrary.wave
        #expect(fnStatic.name == "wave")
        #expect(fnStatic.library == ShaderLibrary.default)

        // Dynamic member lookup on instance
        let fnInstance = bundleLib.distortion
        #expect(fnInstance.name == "distortion")
        #expect(fnInstance.library == bundleLib)
    }

    @Test("ShaderFunction dynamicallyCall and Arguments")
    func testShaderFunctionAndShader() {
        let fn = ShaderLibrary.default.myEffect
        let shader = fn(
            Shader.Argument.float(1.5),
            Shader.Argument.float2(10.0, 20.0),
            Shader.Argument.float3(1.0, 2.0, 3.0),
            Shader.Argument.float4(0.1, 0.2, 0.3, 1.0),
            Shader.Argument.float2(CGPoint(x: 5, y: 15)),
            Shader.Argument.float2(CGSize(width: 100, height: 200)),
            Shader.Argument.float2(CGVector(dx: 2, dy: 4)),
            Shader.Argument.floatArray([0.5, 0.75]),
            Shader.Argument.boundingRect,
            Shader.Argument.color(.red),
            Shader.Argument.colorArray([.blue, .green]),
            Shader.Argument.image(Image("test")),
            Shader.Argument.data(Data())
        )

        #expect(shader.function == fn)
        #expect(shader.arguments.count == 13)
        #expect(!shader.dithersColor)

        var mutableShader = shader
        mutableShader.dithersColor = true
        #expect(mutableShader != shader)
    }

    @Test
    func geometryArgumentsKeepTheirSignedComponentsAndOrder() {
        #expect(Shader.Argument.float2(CGPoint(x: -3.5, y: 8)).storage == .float2(-3.5, 8))
        #expect(Shader.Argument.float2(CGSize(width: 32, height: 12.5)).storage == .float2(32, 12.5))
        #expect(Shader.Argument.float2(CGVector(dx: 0.25, dy: -7)).storage == .float2(0.25, -7))
    }

    @Test
    func sampleOffsetsAndEnabledFlagsRoundTripThroughPublicEffectCases() {
        let shader = ShaderLibrary.default.sample()
        let distortion = _ShaderFilterEffect.EffectKind.distortionEffect(
            shader, maxSampleOffset: CGSize(width: 12.5, height: 4), isEnabled: true
        )
        let layer = _ShaderFilterEffect.EffectKind.layerEffect(
            shader, maxSampleOffset: CGSize(width: 2, height: 20), isEnabled: false
        )
        var modifier = _ShaderFilterEffect(effect: distortion)
        #expect(modifier.effect == distortion)

        modifier.effect = layer
        #expect(modifier.effect == layer)
        #expect(modifier == _ShaderFilterEffect(effect: layer))
        #expect(modifier != _ShaderFilterEffect(effect: distortion))
    }

    @Test("Shader conforms to ShapeStyle and compiles")
    func testShaderShapeStyleAndCompile() async throws {
        let fn = ShaderLibrary.default.passthrough
        let shader = fn()
        let color = shader._resolve(in: EnvironmentValues())
        #expect(color == Color.clear)

        try await shader.compile(as: .colorEffect)
        try await shader.compile(as: .shapeStyle)
        try await shader.compile(as: .distortionEffect)
        try await shader.compile(as: .layerEffect)
    }

    @Test("View Shader Modifiers and _ShaderFilterEffect")
    func testShaderModifiers() {
        let shader = ShaderLibrary.default.tint(Shader.Argument.float(0.5))
        let effect1 = _ShaderFilterEffect(effect: .colorEffect(shader, isEnabled: true))
        let effect2 = _ShaderFilterEffect(effect: .distortionEffect(shader, maxSampleOffset: CGSize(width: 10, height: 10), isEnabled: true))
        let effect3 = _ShaderFilterEffect(effect: .layerEffect(shader, maxSampleOffset: CGSize(width: 5, height: 5), isEnabled: false))

        #expect(effect1 != effect2)
        #expect(effect2 != effect3)

        // View modifiers compile cleanly
        let view = Color.red
            .colorEffect(shader)
            .distortionEffect(shader, maxSampleOffset: CGSize(width: 10, height: 10))
            .layerEffect(shader, maxSampleOffset: CGSize(width: 5, height: 5), isEnabled: false)

        #expect(view != nil)
    }

    @Test("ControlActiveState enum and EnvironmentValues")
    func testControlActiveState() {
        #expect(ControlActiveState.allCases == [.key, .active, .inactive])

        var env = EnvironmentValues()
        #expect(env.controlActiveState == .key)

        env.controlActiveState = .inactive
        #expect(env.controlActiveState == .inactive)
    }
}
