import Testing
import Foundation
@testable import AtomicCore

@Suite("Environment, Fixed Layout, and Foreground Modifiers Tests")
struct EnvironmentFixedLayoutAndForegroundModifiersTests {

    @Test("_EnvironmentKeyTransformModifier transforms environment values")
    func environmentKeyTransformModifierBasics() {
        struct MockKey: EnvironmentKey {
            static let defaultValue: Int = 10
        }

        let modifier = _EnvironmentKeyTransformModifier(keyPath: \EnvironmentValues.lineLimit) { limit in
            limit + 1
        }
        let view = Text("Hello").modifier(modifier)
        #expect(view.modifier.keyPath == \EnvironmentValues.lineLimit)
    }

    @Test("_EnvironmentBackgroundStyleModifier creation")
    func environmentBackgroundStyleModifierBasics() {
        let modifier = _EnvironmentBackgroundStyleModifier()
        let view = Text("Bg").modifier(modifier)
        #expect(type(of: view.modifier) == _EnvironmentBackgroundStyleModifier.self)
    }

    @Test("_FixedSizeLayout proposals and axes")
    func fixedSizeLayoutBasics() {
        let fixed = _FixedSizeLayout(horizontal: true, vertical: false)
        #expect(fixed.horizontal == true)
        #expect(fixed.vertical == false)

        let view = Text("Fixed").modifier(fixed)
        #expect(view.modifier.horizontal == true)
    }

    @Test("_ForegroundColorModifier color assignment")
    func foregroundColorModifierBasics() {
        let modifier = _ForegroundColorModifier(color: Color.red)
        #expect(modifier.color == Color.red)

        let view = Text("Red").modifier(modifier)
        #expect(view.modifier.color == Color.red)
    }

    @Test("_ForegroundLayerColorMatrixEffect matrix assignment")
    func foregroundLayerColorMatrixEffectBasics() {
        let matrix = _ColorMatrix.identity
        let effect = _ForegroundLayerColorMatrixEffect(matrix: matrix)
        #expect(effect.matrix == matrix)
    }

    @Test("_EventDebugTriggers options and flags")
    func eventDebugTriggersBasics() {
        var triggers = _EventDebugTriggers()
        #expect(triggers.flags == 0)

        triggers.enableHover = true
        #expect(triggers.enableHover == true)
        #expect(triggers.flags != 0)
    }
}
