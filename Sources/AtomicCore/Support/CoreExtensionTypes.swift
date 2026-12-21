import Foundation
import struct AtomicGraphics.CGPoint
import AtomicGraph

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
    private var graphicsAnchorPoint: AtomicGraphics.CGPoint

    public var anchorPoint: AtomicGraphics.CGPoint.PlatformValue {
        get { graphicsAnchorPoint.platformValue }
        set { graphicsAnchorPoint = .init(platformValue: newValue) }
    }

    public init(anchorPoint: AtomicGraphics.CGPoint.PlatformValue = .zero) {
        graphicsAnchorPoint = .init(platformValue: anchorPoint)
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

public struct AnyDefinition: Sendable {
    public var name: String

    public init(name: String = "") {
        self.name = name
    }
}
