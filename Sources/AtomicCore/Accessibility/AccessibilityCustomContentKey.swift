import Foundation

/// A key for custom accessibility content.
public struct AccessibilityCustomContentKey: Equatable, Hashable {
    public let id: String
    public let label: Text?

    public init(_ label: Text, id: String) {
        self.label = label
        self.id = id
    }

    public init(_ labelKey: LocalizedStringKey, id: String) {
        self.label = Text(labelKey)
        self.id = id
    }

    public init(_ labelKey: LocalizedStringKey) {
        self.label = Text(labelKey)
        self.id = labelKey.key
    }

    public init(id: String) {
        self.label = nil
        self.id = id
    }

    public static func == (lhs: AccessibilityCustomContentKey, rhs: AccessibilityCustomContentKey) -> Bool {
        lhs.id == rhs.id
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}
