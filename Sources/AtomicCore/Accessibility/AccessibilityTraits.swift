import Foundation

/// A set of traits that characterize the role and behavior of an accessible user interface element.
public struct AccessibilityTraits: SetAlgebra, Sendable {
    public typealias Element = AccessibilityTraits
    public typealias ArrayLiteralElement = AccessibilityTraits

    public var rawValue: UInt64

    public init(rawValue: UInt64 = 0) {
        self.rawValue = rawValue
    }

    public init() {
        self.rawValue = 0
    }

    public init(arrayLiteral elements: AccessibilityTraits...) {
        self.rawValue = elements.reduce(0) { $0 | $1.rawValue }
    }

    public func contains(_ member: AccessibilityTraits) -> Bool {
        (self.rawValue & member.rawValue) == member.rawValue
    }

    public func union(_ other: AccessibilityTraits) -> AccessibilityTraits {
        AccessibilityTraits(rawValue: self.rawValue | other.rawValue)
    }

    public func intersection(_ other: AccessibilityTraits) -> AccessibilityTraits {
        AccessibilityTraits(rawValue: self.rawValue & other.rawValue)
    }

    public func symmetricDifference(_ other: AccessibilityTraits) -> AccessibilityTraits {
        AccessibilityTraits(rawValue: self.rawValue ^ other.rawValue)
    }

    public mutating func insert(_ newMember: AccessibilityTraits) -> (inserted: Bool, memberAfterInsert: AccessibilityTraits) {
        let inserted = !contains(newMember)
        self.rawValue |= newMember.rawValue
        return (inserted, self)
    }

    public mutating func remove(_ member: AccessibilityTraits) -> AccessibilityTraits? {
        if contains(member) {
            self.rawValue &= ~member.rawValue
            return member
        }
        return nil
    }

    public mutating func update(with newMember: AccessibilityTraits) -> AccessibilityTraits? {
        let existing = contains(newMember) ? newMember : nil
        self.rawValue |= newMember.rawValue
        return existing
    }

    public mutating func formUnion(_ other: AccessibilityTraits) {
        self.rawValue |= other.rawValue
    }

    public mutating func formIntersection(_ other: AccessibilityTraits) {
        self.rawValue &= other.rawValue
    }

    public mutating func formSymmetricDifference(_ other: AccessibilityTraits) {
        self.rawValue ^= other.rawValue
    }

    public static let isButton = AccessibilityTraits(rawValue: 1 << 0)
    public static let isHeader = AccessibilityTraits(rawValue: 1 << 1)
    public static let isSelected = AccessibilityTraits(rawValue: 1 << 2)
    public static let isLink = AccessibilityTraits(rawValue: 1 << 3)
    public static let isSearchField = AccessibilityTraits(rawValue: 1 << 4)
    public static let isImage = AccessibilityTraits(rawValue: 1 << 5)
    public static let playsSound = AccessibilityTraits(rawValue: 1 << 6)
    public static let isKeyboardKey = AccessibilityTraits(rawValue: 1 << 7)
    public static let isStaticText = AccessibilityTraits(rawValue: 1 << 8)
    public static let isSummaryElement = AccessibilityTraits(rawValue: 1 << 9)
    public static let updatesFrequently = AccessibilityTraits(rawValue: 1 << 10)
    public static let startsMediaSession = AccessibilityTraits(rawValue: 1 << 11)
    public static let allowsDirectInteraction = AccessibilityTraits(rawValue: 1 << 12)
    public static let causesPageTurn = AccessibilityTraits(rawValue: 1 << 13)
    public static let isModal = AccessibilityTraits(rawValue: 1 << 14)
    public static let isToggle = AccessibilityTraits(rawValue: 1 << 15)
    public static let isTabBar = AccessibilityTraits(rawValue: 1 << 16)
}
