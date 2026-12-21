import Testing
import Foundation
@testable import AtomicCore

@Suite("Visual Compositing and Filter Effects Tests")
@MainActor
struct VisualCompositingAndFilterEffectsTests {

    @Test("_BlendModeEffect properties and modifier behavior")
    func blendModeEffectBasics() {
        let effect = _BlendModeEffect(blendMode: .multiply)
        #expect(effect.blendMode == .multiply)

        let text = Text("Blend me").modifier(effect)
        #expect(text.modifier.blendMode == .multiply)
    }

    @Test("_BlendModeShapeStyle wrapping base style")
    func blendModeShapeStyleBasics() {
        let base = Color.blue
        let styled = _BlendModeShapeStyle(style: base, blendMode: .screen)
        #expect(styled.style == Color.blue)
        #expect(styled.blendMode == .screen)
    }

    @Test("_BlurEffect radius and opaque flag")
    func blurEffectBasics() {
        let blur = _BlurEffect(radius: 12.5, opaque: true)
        #expect(blur.radius == 12.5)
        #expect(blur.opaque == true)

        let view = Text("Blurry").modifier(blur)
        #expect(view.modifier.radius == 12.5)
        #expect(view.modifier.opaque == true)
    }

    @Test("_BrightnessEffect amount and modifier")
    func brightnessEffectBasics() {
        let brightness = _BrightnessEffect(amount: 0.3)
        #expect(brightness.amount == 0.3)

        let view = Text("Bright").modifier(brightness)
        #expect(view.modifier.amount == 0.3)
    }

    @Test("_ColorInvertEffect modifier")
    func colorInvertEffectBasics() {
        let invert = _ColorInvertEffect()
        let view = Text("Inverted").modifier(invert)
        #expect(type(of: view.modifier) == _ColorInvertEffect.self)
    }
}
