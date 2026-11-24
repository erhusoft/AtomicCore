import Foundation

/// A text content type for accessible interfaces.
public struct AccessibilityTextContentType: Sendable, Equatable, Hashable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public static let plain = AccessibilityTextContentType(rawValue: "plain")
    public static let console = AccessibilityTextContentType(rawValue: "console")
    public static let fileSystem = AccessibilityTextContentType(rawValue: "fileSystem")
    public static let messaging = AccessibilityTextContentType(rawValue: "messaging")
    public static let narrative = AccessibilityTextContentType(rawValue: "narrative")
    public static let sourceCode = AccessibilityTextContentType(rawValue: "sourceCode")
    public static let spreadsheet = AccessibilityTextContentType(rawValue: "spreadsheet")
    public static let wordProcessing = AccessibilityTextContentType(rawValue: "wordProcessing")
}
