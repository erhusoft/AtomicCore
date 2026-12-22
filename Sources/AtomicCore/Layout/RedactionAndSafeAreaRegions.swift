import Foundation

/// The reasons for redacting text or visual content (`SwiftUI.RedactionReasons`).
public struct RedactionReasons: OptionSet, Sendable {
    public let rawValue: Int32

    public init(rawValue: Int32) {
        self.rawValue = rawValue
    }

    /// Redacts content to show placeholder content (e.g. skeleton screens).
    public static let placeholder = RedactionReasons(rawValue: 1 << 0)

    /// Redacts content to protect sensitive user information.
    public static let privacy = RedactionReasons(rawValue: 1 << 1)

}

/// A shape that applies a rotation to another shape (`SwiftUI.RotatedShape`).
public struct RotatedShape<S: Shape>: Shape, @unchecked Sendable {
    public var shape: S
    public var angle: Angle
    public var anchor: UnitPoint

    public init(shape: S, angle: Angle, anchor: UnitPoint = .center) {
        self.shape = shape
        self.angle = angle
        self.anchor = anchor
    }

    public func path(in rect: LayoutRect) -> Path {
        shape.path(in: rect).rotated(by: angle.radians, about: anchor, in: rect)
    }

    public func sizeThatFits(_ proposal: ProposedLayoutSize) -> LayoutSize {
        shape.sizeThatFits(proposal)
    }
}

/// An OptionSet specifying which corners of a rounded rectangle to round (`SwiftUI.RoundedRectangularShapeCorners`).
public struct RoundedRectangularShapeCorners: OptionSet, Sendable {
    public let rawValue: Int32

    public init(rawValue: Int32) {
        self.rawValue = rawValue
    }

    public static let topLeading = RoundedRectangularShapeCorners(rawValue: 1 << 0)
    public static let topTrailing = RoundedRectangularShapeCorners(rawValue: 1 << 1)
    public static let bottomLeading = RoundedRectangularShapeCorners(rawValue: 1 << 2)
    public static let bottomTrailing = RoundedRectangularShapeCorners(rawValue: 1 << 3)

    public static let allCorners: RoundedRectangularShapeCorners = [
        .topLeading, .topTrailing, .bottomLeading, .bottomTrailing
    ]
}

/// The regions of the safe area that should be ignored or accounted for (`SwiftUI.SafeAreaRegions`).
public struct SafeAreaRegions: OptionSet, Sendable {
    public let rawValue: Int32

    public init(rawValue: Int32) {
        self.rawValue = rawValue
    }

    /// Safe area insets from system bars and decorations.
    public static let container = SafeAreaRegions(rawValue: 1 << 0)

    /// Safe area insets from the on-screen keyboard.
    public static let keyboard = SafeAreaRegions(rawValue: 1 << 1)

    /// All safe area regions.
    public static let all: SafeAreaRegions = [.container, .keyboard]
}

/// Behavior for adjusting scroll content offsets during dynamic layout changes (`SwiftUI.ScrollContentOffsetAdjustmentBehavior`).
public struct ScrollContentOffsetAdjustmentBehavior: Equatable, Hashable, Sendable {
    private enum Kind: Hashable, Sendable {
        case automatic
        case disabled
    }

    private let kind: Kind

    public static let automatic = ScrollContentOffsetAdjustmentBehavior(kind: .automatic)
    public static let disabled = ScrollContentOffsetAdjustmentBehavior(kind: .disabled)
}

extension EnvironmentValues {
    private struct RedactionReasonsKey: EnvironmentKey {
        static let defaultValue: RedactionReasons = []
    }

    private struct PrivacySensitiveKey: EnvironmentKey {
        static let defaultValue = false
    }

    fileprivate var isPrivacySensitive: Bool {
        get { self[PrivacySensitiveKey.self] }
        set { self[PrivacySensitiveKey.self] = newValue }
    }

    /// Whether what is drawn is hidden: a placeholder, or something private while private things are not shown.
    var obscuresContent: Bool {
        redactionReasons.contains(.placeholder) || (redactionReasons.contains(.privacy) && isPrivacySensitive)
    }

    /// The redaction reasons applied in this environment.
    public var redactionReasons: RedactionReasons {
        get { self[RedactionReasonsKey.self] }
        set { self[RedactionReasonsKey.self] = newValue }
    }
}

extension View {
    /// Applies a redaction reason to this view hierarchy.
    public func redacted(reason: RedactionReasons) -> some View {
        transformEnvironment(\.redactionReasons) { $0.formUnion(reason) }
    }

    /// Marks this view as private, so that the privacy redaction hides it (`SwiftUI.View.privacySensitive(_:)`).
    nonisolated public func privacySensitive(_ sensitive: Bool = true) -> some View {
        environment(\.isPrivacySensitive, sensitive)
    }

    /// Removes all redaction reasons from this view hierarchy.
    public func unredacted() -> some View {
        environment(\.redactionReasons, [])
    }
}

extension Shape {
    /// Returns a new shape rotated by the specified angle around an anchor.
    public func rotation(_ angle: Angle, anchor: UnitPoint = .center) -> RotatedShape<Self> {
        RotatedShape(shape: self, angle: angle, anchor: anchor)
    }
}

extension DisplayListContent {
    static func redactionPlaceholder(size: LayoutSize, color: Color) -> Self {
        .roundedRect(cornerRadius: max(0, min(4, min(size.width, size.height) / 2)),
                     colorRed: color.red, colorGreen: color.green, colorBlue: color.blue,
                     colorAlpha: color.opacity * 0.2)
    }
}
