import Testing
import Foundation
@testable import AtomicCore

@Suite("Internal Views and Action Modifiers Tests")
@MainActor
struct InternalViewsAndModifiersTests {

    @Test("_AnimationView structure and body evaluation")
    func animationViewBasics() {
        let animView = _AnimationView(content: Text("Animated content"), animation: .easeInOut)
        #expect(animView.animation == .easeInOut)
        let body = animView.body
        #expect(type(of: body) == Text.self)
    }

    @Test("_AppearanceActionModifier onAppear and onDisappear callbacks")
    func appearanceActionModifierBasics() {
        final class Box: @unchecked Sendable {
            var appearFired = false
            var disappearFired = false
        }
        let box = Box()

        let modifier = _AppearanceActionModifier(
            appear: { box.appearFired = true },
            disappear: { box.disappearFired = true }
        )

        modifier.appear?()
        #expect(box.appearFired == true)

        modifier.disappear?()
        #expect(box.disappearFired == true)

        let text = Text("Hello").modifier(modifier)
        #expect(text.content == Text("Hello"))
    }

    @Test("_BackdropEffect and _BackdropEffectPlaceholder")
    func backdropEffectBasics() {
        let effect = _BackdropEffect()
        let placeholder = _BackdropEffectPlaceholder()
        #expect(type(of: effect) == _BackdropEffect.self)
        #expect(type(of: placeholder) == _BackdropEffectPlaceholder.self)
    }

    @Test("_BackgroundStyleModifier style wrapping")
    func backgroundStyleModifierBasics() {
        let modifier = _BackgroundStyleModifier(style: Color.red)
        let styledView = Text("Title").modifier(modifier)
        #expect(styledView.modifier.style == Color.red)
    }
}
