import Foundation
import struct AtomicGraphics.CGRect
import AtomicGraph

// MARK: - Date Formatting & DateStyle

extension Text {
    /// Date display style for text (`SwiftUICore.Text.DateStyle`).
    public struct DateStyle: Sendable, Hashable {
        public let rawValue: Int

        public init(rawValue: Int) {
            self.rawValue = rawValue
        }

        public static let time = DateStyle(rawValue: 1)
        public static let date = DateStyle(rawValue: 2)
        public static let relative = DateStyle(rawValue: 3)
        public static let offset = DateStyle(rawValue: 4)
        public static let timer = DateStyle(rawValue: 5)
    }
}

// MARK: - Debug & Storage Bases

/// Base storage class for debug replaceable views (`SwiftUICore.DebugReplaceableViewStorageBase`).
open class DebugReplaceableViewStorageBase: @unchecked Sendable {
    public let id: UUID

    public init(id: UUID = UUID()) {
        self.id = id
    }
}

/// Definition builder utility (`SwiftUICore.DefinitionBuilder`).
public struct DefinitionBuilder: Sendable {
    public init() {}
}

/// Empty definition placeholder (`SwiftUICore.EmptyDefinition`).
public struct EmptyDefinition: Sendable {
    public init() {}
}

// MARK: - DepthTraitKey & Concurrency Flags

/// Trait key for depth layers (`SwiftUICore.DepthTraitKey`).
public struct DepthTraitKey: Sendable {
    public static var defaultValue: Double { 0.0 }
}

/// Runtime check flag for concurrency verification (`SwiftUICore.EnableRuntimeConcurrencyCheck`).
public struct EnableRuntimeConcurrencyCheck: @unchecked Sendable {
    public static var isEnabled: Bool { true }
}

// MARK: - FixedRoundedRect & FormatArgument

/// Geometry descriptor for rounded rectangles (`SwiftUICore.FixedRoundedRect`).
public struct FixedRoundedRect: Sendable, Equatable {
    private var graphicsRect: AtomicGraphics.CGRect
    public var cornerRadius: Double

    public var rect: AtomicGraphics.CGRect.PlatformValue {
        get { graphicsRect.platformValue }
        set { graphicsRect = .init(platformValue: newValue) }
    }

    public init(rect: AtomicGraphics.CGRect.PlatformValue = .zero, cornerRadius: Double = 0) {
        graphicsRect = .init(platformValue: rect)
        self.cornerRadius = cornerRadius
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        // Preserve the platform's equality for rectangles with signed dimensions.
        lhs.rect == rhs.rect && lhs.cornerRadius == rhs.cornerRadius
    }
}

extension LocalizedStringKey {
    /// Internal format argument for localized string keys (`SwiftUICore.LocalizedStringKey.FormatArgument`).
    public struct FormatArgument: Sendable, Equatable {
        public var value: String

        public init(value: String) {
            self.value = value
        }
    }
}

// MARK: - IDView & Text Attributes

/// Internal ID-tagged view (`SwiftUICore.IDView`).
public struct IDView<Content: View, ID: Hashable>: View {
    public var content: Content
    public var id: ID

    public init(content: Content, id: ID) {
        self.content = content
        self.id = id
    }

    public var body: some View {
        content
    }
}
extension IDView: Sendable where Content: Sendable, ID: Sendable {}

