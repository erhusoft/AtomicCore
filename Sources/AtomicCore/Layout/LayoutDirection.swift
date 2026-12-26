import Foundation

/// The direction in which layout occurs (`SwiftUI.LayoutDirection`).
public enum LayoutDirection: CaseIterable, Hashable, Sendable {
    /// Left-to-right layout.
    case leftToRight

    /// Right-to-left layout.
    case rightToLeft
}

/// The behavior of an asset or element with respect to layout direction (`SwiftUI.LayoutDirectionBehavior`).
public enum LayoutDirectionBehavior: Hashable, Sendable {
    /// Mirrors content automatically when the layout direction is right-to-left.
    case mirrors

    /// Does not mirror content regardless of layout direction.
    case fixed
}

/// A direction along the horizontal axis (`SwiftUI.HorizontalDirection`).
public enum HorizontalDirection: CaseIterable, Hashable, Sendable {
    /// Toward the leading edge.
    case leading

    /// Toward the trailing edge.
    case trailing

    /// Several of them (`SwiftUI.HorizontalDirection.Set`).
    public struct Set: OptionSet, Hashable, Sendable {
        public let rawValue: Int8

        public init(rawValue: Int8) {
            self.rawValue = rawValue
        }

        public init(_ direction: HorizontalDirection) {
            self = direction == .leading ? .leading : .trailing
        }

        public static let leading = Set(rawValue: 1)
        public static let trailing = Set(rawValue: 2)
        public static let all: Set = [.leading, .trailing]
    }
}

/// An edge along the horizontal axis (`SwiftUI.HorizontalEdge`).
@frozen public enum HorizontalEdge: Int8, CaseIterable, Codable, Hashable, Sendable {
    /// The leading horizontal edge.
    case leading

    /// The trailing horizontal edge.
    case trailing

    /// An efficient set representation of horizontal edges.
    public struct Set: OptionSet, Sendable {
        public let rawValue: Int8

        public init(rawValue: Int8) {
            self.rawValue = rawValue
        }

        /// The set with only `edge` in it.
        public init(_ edge: HorizontalEdge) { self.init(rawValue: 1 << edge.rawValue) }

        public static let leading = Set(rawValue: 1 << 0)
        public static let trailing = Set(rawValue: 1 << 1)
        public static let all: Set = [.leading, .trailing]
    }
}

/// An edge along the vertical axis (`SwiftUI.VerticalEdge`).
@frozen public enum VerticalEdge: Int8, CaseIterable, Codable, Hashable, Sendable {
    /// The top edge.
    case top

    /// The bottom edge.
    case bottom

    /// An efficient set representation of vertical edges.
    public struct Set: OptionSet, Sendable {
        public let rawValue: Int8

        public init(rawValue: Int8) {
            self.rawValue = rawValue
        }

        /// The set with only `edge` in it.
        public init(_ edge: VerticalEdge) { self.init(rawValue: 1 << edge.rawValue) }

        public static let top = Set(rawValue: 1 << 0)
        public static let bottom = Set(rawValue: 1 << 1)
        public static let all: Set = [.top, .bottom]
    }
}

extension EnvironmentValues {
    private struct LayoutDirectionKey: EnvironmentKey {
        static let defaultValue: LayoutDirection = .leftToRight
    }

    /// The layout direction of the environment.
    public var layoutDirection: LayoutDirection {
        get { self[LayoutDirectionKey.self] }
        set { self[LayoutDirectionKey.self] = newValue }
    }
}

nonisolated extension View {
    /// Sets the layout direction behavior for this view.
    public func layoutDirectionBehavior(_ behavior: LayoutDirectionBehavior) -> some View {
        modifier(_LayoutDirectionBehaviorModifier(behavior: behavior))
    }
}

private struct _LayoutDirectionBehaviorModifier: _RemoveGlobalActorIsolation, ViewModifier {
    let behavior: LayoutDirectionBehavior
    @Environment(\.layoutDirection) private var layoutDirection

    func body(content: Content) -> some View {
        let mirror = behavior == .mirrors && layoutDirection == .rightToLeft
        return content.scaleEffect(x: mirror ? -1 : 1, y: 1)
    }
}
