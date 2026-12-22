import Foundation

/// The visibility of a user interface element (`SwiftUI.Visibility`).
public enum Visibility: CaseIterable, Hashable, Sendable {
    /// The element is visible.
    case visible

    /// The element is hidden.
    case hidden

    /// The element automatically decides its visibility based on context.
    case automatic
}

/// The horizontal or vertical size class of a view (`SwiftUI.UserInterfaceSizeClass`).
public enum UserInterfaceSizeClass: CaseIterable, Hashable, Sendable {
    /// A compact size class (e.g. iPhone portrait).
    case compact

    /// A regular size class (e.g. iPad, desktop macOS/Windows).
    case regular
}

/// A direction along the vertical axis (`SwiftUI.VerticalDirection`).
public enum VerticalDirection: CaseIterable, Hashable, Sendable {
    /// Upward.
    case up

    /// Downward.
    case down

    /// Several of them (`SwiftUI.VerticalDirection.Set`).
    public struct Set: OptionSet, Hashable, Sendable {
        public let rawValue: Int8

        public init(rawValue: Int8) {
            self.rawValue = rawValue
        }

        public init(_ direction: VerticalDirection) {
            self = direction == .up ? .up : .down
        }

        public static let up = Set(rawValue: 1)
        public static let down = Set(rawValue: 2)
        public static let all: Set = [.up, .down]
    }
}

/// The role of a shape when rendering background or strokes (`SwiftUI.ShapeRole`).
public enum ShapeRole: CaseIterable, Hashable, Sendable {
    /// A fill shape role.
    case fill

    /// A stroke shape role.
    case stroke

    /// A separator role.
    case separator
}

extension EnvironmentValues {
    private struct HorizontalSizeClassKey: EnvironmentKey {
        static let defaultValue: UserInterfaceSizeClass? = .regular
    }

    private struct VerticalSizeClassKey: EnvironmentKey {
        static let defaultValue: UserInterfaceSizeClass? = .regular
    }

    /// The horizontal size class of this environment.
    public var horizontalSizeClass: UserInterfaceSizeClass? {
        get { self[HorizontalSizeClassKey.self] }
        set { self[HorizontalSizeClassKey.self] = newValue }
    }

    /// The vertical size class of this environment.
    public var verticalSizeClass: UserInterfaceSizeClass? {
        get { self[VerticalSizeClassKey.self] }
        set { self[VerticalSizeClassKey.self] = newValue }
    }
}
