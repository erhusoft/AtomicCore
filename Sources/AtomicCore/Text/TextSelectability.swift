import Foundation

/// A type that defines whether text is selectable (`SwiftUI.TextSelectability`).
public protocol TextSelectability: Sendable {
    /// A Boolean value indicating whether text selection is allowed.
    var allowsSelection: Bool { get }
}

/// A text selectability type that disables text selection (`SwiftUI.DisabledTextSelectability`).
public struct DisabledTextSelectability: TextSelectability, Hashable, Sendable {
    public init() {}

    public var allowsSelection: Bool {
        false
    }
}

/// A text selectability type that enables text selection (`SwiftUI.EnabledTextSelectability`).
public struct EnabledTextSelectability: TextSelectability, Hashable, Sendable {
    public init() {}

    public var allowsSelection: Bool {
        true
    }
}

extension TextSelectability where Self == DisabledTextSelectability {
    /// Disables text selection.
    public static var disabled: DisabledTextSelectability {
        DisabledTextSelectability()
    }
}

extension TextSelectability where Self == EnabledTextSelectability {
    /// Enables text selection.
    public static var enabled: EnabledTextSelectability {
        EnabledTextSelectability()
    }
}

extension EnvironmentValues {
    private struct TextSelectabilityKey: EnvironmentKey {
        static let defaultValue: (any TextSelectability)? = nil
    }

    /// The text selectability strategy in the environment.
    public var textSelectability: (any TextSelectability)? {
        get { self[TextSelectabilityKey.self] }
        set { self[TextSelectabilityKey.self] = newValue }
    }
}

nonisolated extension View {
    /// Configures the selectability of text within this view hierarchy.
    public func textSelection<S: TextSelectability>(_ selectability: S) -> some View {
        environment(\.textSelectability, selectability)
    }
}
