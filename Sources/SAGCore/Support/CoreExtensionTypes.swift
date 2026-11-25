import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(WinCoreGraphics)
import WinCoreGraphics
#endif
import SwiftAttributeGraph

// MARK: - Box Bases for Type Erasure & Storage

/// Base class for type-erased anchor storage (`SwiftUICore.AnchorBoxBase`).
open class AnchorBoxBase<T>: @unchecked Sendable {
    public init() {}
}

/// Base class for type-erased anchor value storage (`SwiftUICore.AnchorValueBoxBase`).
open class AnchorValueBoxBase<T>: @unchecked Sendable {
    public init() {}
}

/// Base class for type-erased gesture storage (`SwiftUICore.AnyGestureStorageBase`).
open class AnyGestureStorageBase<Value>: @unchecked Sendable {
    public init() {}
}

/// Base class for type-erased shape storage (`SwiftUICore.AnyShapeBox`).
open class AnyShapeBox: @unchecked Sendable {
    public init() {}
}

/// Base class for type-erased transition storage (`SwiftUICore.AnyTransitionBox`).
open class AnyTransitionBox: @unchecked Sendable {
    public init() {}
}

/// Base class for type-erased text modifier (`SwiftUICore.AnyTextModifier`).
open class AnyTextModifier: @unchecked Sendable {
    public init() {}
}

/// Base class for type-erased text storage (`SwiftUICore.AnyTextStorage`).
open class AnyTextStorage: @unchecked Sendable {
    public init() {}
}

// MARK: - Layout & Trait Keys

/// Anchored layout configuration (`SwiftUICore.Text.LayoutKey.AnchoredLayout`).
public struct AnchoredLayout: Sendable, Equatable {
    public var anchorPoint: CGPoint

    public init(anchorPoint: CGPoint = .zero) {
        self.anchorPoint = anchorPoint
    }
}

/// Environment key indicating whether the view hierarchy appears active (`SwiftUICore.AppearsActiveKey`).
public struct AppearsActiveKey: EnvironmentKey, Sendable {
    public static var defaultValue: Bool { true }
}

/// Trait key for transition eligibility (`SwiftUICore.CanTransitionTraitKey`).
public struct CanTransitionTraitKey: Sendable {
    public static var defaultValue: Bool { true }
}

/// Corner identification enum (`SwiftUICore.Corner`).
public enum Corner: Sendable, Hashable {
    case topLeft
    case topRight
    case bottomLeft
    case bottomRight
}

// MARK: - Attributed String Keys & Scopes

extension AttributeScopes {
    public struct SAGSwiftUIAttributes: Sendable, Equatable {
        public enum BackgroundColorAttribute: Sendable, Hashable {
            case color(Color)
        }

        public enum AdaptiveImageGlyphAttribute: Sendable, Hashable {
            case glyphName(String)
        }

        public init() {}
    }

    public static var swiftUI: SAGSwiftUIAttributes {
        SAGSwiftUIAttributes()
    }
}

public typealias BackgroundColorAttribute = AttributeScopes.SAGSwiftUIAttributes.BackgroundColorAttribute
public typealias AdaptiveImageGlyphAttribute = AttributeScopes.SAGSwiftUIAttributes.AdaptiveImageGlyphAttribute

/// Attribute container proxy (`SwiftUICore.AttributeContainerProxy`).
public struct AttributeContainerProxy: Sendable {
    public var count: Int

    public init(count: Int = 0) {
        self.count = count
    }
}

/// Dynamic lookup helper for attributes (`SwiftUICore.AttributeDynamicLookup`).
public struct AttributeDynamicLookup: Sendable {
    public var identifier: String

    public init(identifier: String = "default") {
        self.identifier = identifier
    }
}

/// Generic definition container (`SwiftUICore.AnyDefinition`).
public struct AnyDefinition: Sendable {
    public var name: String

    public init(name: String = "") {
        self.name = name
    }
}
