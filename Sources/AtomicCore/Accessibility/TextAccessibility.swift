import Foundation
#if canImport(Accessibility)
import Accessibility
import CoreGraphics
#endif

/// What a text, or a part of it, says of itself to who reads the screen.
struct TextAccessibility: Equatable, Sendable {
    var label: Text?
    var headingLevel: AccessibilityHeadingLevel?
    var contentType: AccessibilityTextContentType?
}

extension Text {
    /// Reads `label` instead of this text (`SwiftUI.Text.accessibilityLabel(_:)`).
    public func accessibilityLabel(_ label: Text) -> Text { saying { $0.label = label } }

    public func accessibilityLabel(_ labelKey: LocalizedStringKey) -> Text { accessibilityLabel(Text(labelKey)) }

    #if canImport(Darwin)
    @_disfavoredOverload
    public func accessibilityLabel(_ label: LocalizedStringResource) -> Text { accessibilityLabel(Text(label)) }
    #endif

    @_disfavoredOverload
    public func accessibilityLabel<S: StringProtocol>(_ label: S) -> Text { accessibilityLabel(Text(label)) }

    /// Tells the level of the heading this text is (`SwiftUI.Text.accessibilityHeading(_:)`).
    public func accessibilityHeading(_ level: AccessibilityHeadingLevel) -> Text { saying { $0.headingLevel = level } }

    /// Tells what kind of text this is (`SwiftUI.Text.accessibilityTextContentType(_:)`).
    public func accessibilityTextContentType(_ value: AccessibilityTextContentType) -> Text { saying { $0.contentType = value } }

    private func saying(_ change: (inout TextAccessibility) -> Void) -> Text {
        var copy = self
        var modifier = Modifier()
        // The last thing said of a text is what counts, unlike how it looks.
        var said = TextAccessibility()
        change(&said)
        modifier.accessibility = said
        copy.modifiers.append(modifier)
        return copy
    }

    /// What is read when it is not the text itself.
    var accessibilityReading: String? {
        if let label = modifiers.last(where: { $0.accessibility?.label != nil })?.accessibility?.label {
            return label.accessibilityReading ?? label.rawString
        }
        guard case let .combined(first, second) = storage else { return nil }
        let (one, other) = (first.accessibilityReading, second.accessibilityReading)
        guard one != nil || other != nil else { return nil }
        return (one ?? first.rawString) + (other ?? second.rawString)
    }

    /// The heading and the kind of text said of the whole.
    var accessibilityTraits: TextAccessibility? {
        let said = modifiers.compactMap(\.accessibility)
        guard !said.isEmpty else { return nil }
        return TextAccessibility(headingLevel: said.last { $0.headingLevel != nil }?.headingLevel,
                                 contentType: said.last { $0.contentType != nil }?.contentType)
    }
}

extension Color {
    /// The name the system reads for this color.
    var accessibilityName: String {
        #if canImport(Accessibility)
        AXNameFromColor(CGColor(srgbRed: red, green: green, blue: blue, alpha: opacity))
        #else
        ""
        #endif
    }
}
