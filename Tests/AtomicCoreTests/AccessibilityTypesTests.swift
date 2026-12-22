import Testing
@testable import AtomicCore

@Suite("AccessibilityTypesTests")
@MainActor
struct AccessibilityTypesTests {
    @Test
    func testAccessibilityTraitsSetAlgebra() {
        var traits: AccessibilityTraits = [.isButton, .isHeader]
        #expect(traits.contains(.isButton))
        #expect(traits.contains(.isHeader))
        #expect(!traits.contains(.isSelected))

        traits.insert(.isSelected)
        #expect(traits.contains(.isSelected))

        traits.remove(.isButton)
        #expect(!traits.contains(.isButton))
        #expect(traits.contains(.isSelected))

        let union = traits.union([.isLink, .isToggle])
        #expect(union.contains(.isLink))
        #expect(union.contains(.isToggle))
        #expect(union.contains(.isSelected))
    }

    @Test
    func testAccessibilityHeadingLevel() {
        #expect(AccessibilityHeadingLevel.unspecified.rawValue == 0)
        #expect(AccessibilityHeadingLevel.h1.rawValue == 1)
        #expect(AccessibilityHeadingLevel.h6.rawValue == 6)
    }

    @Test
    func testAccessibilityTextContentType() {
        #expect(AccessibilityTextContentType.plain == .plain)
        #expect(AccessibilityTextContentType.sourceCode.rawValue == "sourceCode")
        #expect(AccessibilityTextContentType.console.rawValue == "console")
    }

    @Test
    func testAccessibilityCustomContentKey() {
        let key1 = AccessibilityCustomContentKey(Text("Score"), id: "score_key")
        let key2 = AccessibilityCustomContentKey(id: "score_key")
        let key3 = AccessibilityCustomContentKey(id: "other_key")

        #expect(key1 == key2)
        #expect(key1 != key3)
        #expect(key1.label != nil)
    }

    @Test
    func testLocalizedStringKey() {
        let key: LocalizedStringKey = "Hello \(123)"
        #expect(key.key == "Hello %lld")
        let t = Text(key)
        if case .verbatim(let str) = t.storage {
            #expect(str == "Hello 123")
        } else {
            Issue.record("Expected verbatim storage")
        }
    }
}
