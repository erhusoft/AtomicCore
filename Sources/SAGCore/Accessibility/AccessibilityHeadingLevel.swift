import Foundation

/// A level for accessibility headings.
@frozen public enum AccessibilityHeadingLevel: UInt, Sendable, Equatable, Hashable {
    case unspecified = 0
    case h1 = 1
    case h2 = 2
    case h3 = 3
    case h4 = 4
    case h5 = 5
    case h6 = 6
}
