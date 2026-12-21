import Testing
import Foundation
@testable import AtomicCore

@Suite("Preference and Transaction Modifiers and Views Tests")
@MainActor
struct PreferenceAndTransactionModifiersAndViewsTests {

    struct TestKey: PreferenceKey {
        static let defaultValue: Int = 0
        static func reduce(value: inout Int, nextValue: () -> Int) {
            value += nextValue()
        }
    }

    @Test("_OverlayPreferenceModifier creation")
    func overlayPreferenceModifierBasics() {
        let modifier = _OverlayPreferenceModifier(key: TestKey.self, alignment: .bottom) { val in
            Text("Count: \(val)")
        }
        let view = Text("Base").modifier(modifier)
        #expect(view.modifier.alignment == .bottom)
    }

    @Test("_PreferenceActionModifier action execution")
    func preferenceActionModifierBasics() {
        var observed = 0
        let modifier = _PreferenceActionModifier(key: TestKey.self) { val in
            observed = val
        }
        modifier.action(42)
        #expect(observed == 42)

        let view = Text("Action").modifier(modifier)
        #expect(view != nil)
    }

    @Test("_PreferenceReadingView content closure")
    func preferenceReadingViewBasics() {
        let readingView = _PreferenceReadingView(key: TestKey.self) { val in
            Text("Value: \(val)")
        }
        #expect(type(of: readingView) == _PreferenceReadingView<TestKey, Text>.self)
    }

    @Test("_PreferenceTransformModifier transform")
    func preferenceTransformModifierBasics() {
        let modifier = _PreferenceTransformModifier(key: TestKey.self) { val in
            val += 10
        }
        var current = 5
        modifier.transform(&current)
        #expect(current == 15)
    }

    @Test("_PreferenceValue structure")
    func preferenceValueBasics() {
        let prefVal = _PreferenceValue<TestKey>(value: 100)
        #expect(prefVal.value == 100)
    }

    @Test("_PushPopTransactionModifier push and pop")
    func pushPopTransactionModifierBasics() {
        let modifier = _PushPopTransactionModifier { t in
            t.disablesAnimations = true
        }
        var trans = Transaction()
        modifier.transform(&trans)
        #expect(trans.disablesAnimations == true)

        let view = Text("Trans").modifier(modifier)
        #expect(view != nil)
    }

    @Test("_TransactionModifier transform")
    func transactionModifierBasics() {
        let modifier = _TransactionModifier { t in
            t.animation = Animation.linear
        }
        var trans = Transaction()
        modifier.transform(&trans)
        #expect(trans.animation == Animation.linear)
    }
}
