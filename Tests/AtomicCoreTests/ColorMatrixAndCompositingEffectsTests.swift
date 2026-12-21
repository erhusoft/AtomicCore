import Testing
import Foundation
@testable import AtomicCore

@Suite("Color Matrix and Compositing Effects Tests")
@MainActor
struct ColorMatrixAndCompositingEffectsTests {

    @Test("_ColorMatrix identity and row subscripts")
    func colorMatrixBasics() {
        let identity = _ColorMatrix.identity
        #expect(identity.m11 == 1.0)
        #expect(identity.m22 == 1.0)
        #expect(identity.m33 == 1.0)
        #expect(identity.m44 == 1.0)
        #expect(identity.m55 == 1.0)
        #expect(identity.m12 == 0.0)

        var custom = _ColorMatrix()
        custom.m11 = 2.0
        #expect(custom.m11 == 2.0)
    }

    @Test("_ColorMatrixEffect modifier")
    func colorMatrixEffectBasics() {
        let matrix = _ColorMatrix.identity
        let effect = _ColorMatrixEffect(matrix: matrix)
        #expect(effect.matrix == matrix)

        let text = Text("ColorMatrix").modifier(effect)
        #expect(text.modifier.matrix == matrix)
    }

    @Test("_ColorMonochromeEffect properties")
    func colorMonochromeEffectBasics() {
        let effect = _ColorMonochromeEffect(amount: 0.8, color: Color.gray)
        #expect(effect.amount == 0.8)
        #expect(effect.color == Color.gray)

        let view = Text("Monochrome").modifier(effect)
        #expect(view.modifier.amount == 0.8)
    }

    @Test("_ColorMultiplyEffect properties")
    func colorMultiplyEffectBasics() {
        let effect = _ColorMultiplyEffect(color: Color.red)
        #expect(effect.color == Color.red)

        let view = Text("Multiplied").modifier(effect)
        #expect(view.modifier.color == Color.red)
    }

    @Test("_CompositingGroupEffect modifier")
    func compositingGroupEffectBasics() {
        let effect = _CompositingGroupEffect()
        let view = Text("Composited").modifier(effect)
        #expect(type(of: view.modifier) == _CompositingGroupEffect.self)
    }
}
