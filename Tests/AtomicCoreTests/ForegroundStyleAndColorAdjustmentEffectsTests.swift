import Testing
import Foundation
@testable import AtomicCore

@Suite("Foreground Style and Color Adjustment Effects Tests")
@MainActor
struct ForegroundStyleAndColorAdjustmentEffectsTests {

    @Test("_ForegroundStyleModifier with single style")
    func foregroundStyleModifierSingle() {
        let modifier = _ForegroundStyleModifier(style: Color.blue)
        #expect(modifier.style == Color.blue)

        let view = Text("Hello").modifier(modifier)
        #expect(view.modifier.style == Color.blue)
    }

    @Test("_ForegroundStyleModifier2 with dual styles")
    func foregroundStyleModifierDual() {
        let modifier = _ForegroundStyleModifier2(primary: Color.red, secondary: Color.green)
        #expect(modifier.primary == Color.red)
        #expect(modifier.secondary == Color.green)

        let view = Text("Dual").modifier(modifier)
        #expect(view.modifier.primary == Color.red)
        #expect(view.modifier.secondary == Color.green)
    }

    @Test("_ForegroundStyleModifier3 with triple styles")
    func foregroundStyleModifierTriple() {
        let modifier = _ForegroundStyleModifier3(
            primary: Color.red,
            secondary: Color.green,
            tertiary: Color.blue
        )
        #expect(modifier.primary == Color.red)
        #expect(modifier.secondary == Color.green)
        #expect(modifier.tertiary == Color.blue)

        let view = Text("Triple").modifier(modifier)
        #expect(view.modifier.tertiary == Color.blue)
    }

    @Test("_ForegroundLayerViewModifier structure")
    func foregroundLayerViewModifierBasics() {
        let modifier = _ForegroundLayerViewModifier()
        let view = Text("Layer").modifier(modifier)
        #expect(type(of: view.modifier) == _ForegroundLayerViewModifier.self)
    }

    @Test("_GrayscaleEffect value")
    func grayscaleEffectBasics() {
        let effect = _GrayscaleEffect(amount: 0.8)
        #expect(effect.amount == 0.8)

        let view = Text("Gray").modifier(effect)
        #expect(view.modifier.amount == 0.8)
    }

    @Test("_LuminanceToAlphaEffect creation")
    func luminanceToAlphaEffectBasics() {
        let effect = _LuminanceToAlphaEffect()
        let view = Text("Luma").modifier(effect)
        #expect(type(of: view.modifier) == _LuminanceToAlphaEffect.self)
    }

    @Test("_SaturationEffect amount")
    func saturationEffectBasics() {
        let effect = _SaturationEffect(amount: 1.5)
        #expect(effect.amount == 1.5)

        let view = Text("Sat").modifier(effect)
        #expect(view.modifier.amount == 1.5)
    }
}
