import Testing
import Foundation
@testable import AtomicCore

@Suite("Alignment, Animatable, and Preference Modifiers Tests")
struct AlignmentAnimatablePreferenceModifiersTests {

    @Test("_AlignmentWritingModifier modifier behavior")
    func alignmentWritingModifierBasics() {
        let modifier = _AlignmentWritingModifier(alignment: .bottomTrailing)
        #expect(modifier.alignment == .bottomTrailing)

        let view = Text("Align").modifier(modifier)
        #expect(view.modifier.alignment == .bottomTrailing)
    }

    @Test("_AnyAnimatableData type erasure and zero vector")
    func anyAnimatableDataBasics() {
        var animData = _AnyAnimatableData(Double(42.0))
        #expect(animData.magnitudeSquared > 0)

        let zero = _AnyAnimatableData.zero
        #expect(zero.magnitudeSquared == 0)

        animData.scale(by: 2.0)
        #expect(animData.magnitudeSquared > 42.0 * 42.0)
    }

    @Test("_BackgroundPreferenceModifier properties")
    func backgroundPreferenceModifierBasics() {
        struct MockKey: PreferenceKey {
            static let defaultValue: String = "none"
            static func reduce(value: inout String, nextValue: () -> String) {
                value = nextValue()
            }
        }

        let modifier = _BackgroundPreferenceModifier<MockKey, Text>(key: MockKey.self, content: Text("Bg"))
        let view = Text("Main").modifier(modifier)
        #expect(view.modifier.content == Text("Bg"))
    }

    @Test("_BindingActionModifier action callback")
    func bindingActionModifierBasics() {
        final class Box: @unchecked Sendable {
            var triggered = false
        }
        let box = Box()
        let modifier = _BindingActionModifier {
            box.triggered = true
        }

        modifier.action()
        #expect(box.triggered == true)
    }

    @Test("_DelayedPreferenceView wraps content view")
    func delayedPreferenceViewBasics() {
        let delayed = _DelayedPreferenceView(content: Text("Delayed"))
        #expect(delayed.body == Text("Delayed"))
    }
}
