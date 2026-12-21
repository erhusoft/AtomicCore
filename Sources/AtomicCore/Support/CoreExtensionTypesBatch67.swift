import Foundation
import struct AtomicGraphics.CGPoint
import AtomicGraph

// MARK: - TraitKeys

/// Trait key indicating auxiliary content (`SwiftUICore.IsAuxiliaryContentTraitKey`).
public struct IsAuxiliaryContentTraitKey: _ViewTraitKey {
    public static var defaultValue: Bool { false }
}

/// Trait key indicating an empty view (`SwiftUICore.IsEmptyViewTraitKey`).
public struct IsEmptyViewTraitKey: _ViewTraitKey {
    public static var defaultValue: Bool { false }
}

/// Trait key indicating an expanded item (`SwiftUICore.IsExpandedTraitKey`).
public struct IsExpandedTraitKey: _ViewTraitKey {
    public static var defaultValue: Bool { false }
}

/// Trait key indicating a leaf element (`SwiftUICore.IsLeafTraitKey`).
public struct IsLeafTraitKey: _ViewTraitKey {
    public static var defaultValue: Bool { false }
}

/// Trait key indicating a section footer (`SwiftUICore.IsSectionFooterTraitKey`).
public struct IsSectionFooterTraitKey: _ViewTraitKey {
    public static var defaultValue: Bool { false }
}

/// Trait key indicating a section header (`SwiftUICore.IsSectionHeaderTraitKey`).
public struct IsSectionHeaderTraitKey: _ViewTraitKey {
    public static var defaultValue: Bool { false }
}

/// Trait key indicating a sectioned item (`SwiftUICore.IsSectionedTraitKey`).
public struct IsSectionedTraitKey: _ViewTraitKey {
    public static var defaultValue: Bool { false }
}

/// Trait key for layout priority (`SwiftUICore.LayoutPriorityTraitKey`).
public struct LayoutPriorityTraitKey: _ViewTraitKey {
    public static var defaultValue: Double { 0.0 }
}

/// Trait key for preview color scheme (`SwiftUICore.PreviewColorSchemeTraitKey`).
public struct PreviewColorSchemeTraitKey: _ViewTraitKey {
    public static var defaultValue: ColorScheme? { nil }
}

// MARK: - Geometry & Graphics Box

/// Geometry line segment representation (`SwiftUICore.Line`).
public struct Line: Sendable, Equatable {
    private var graphicsStart: AtomicGraphics.CGPoint
    private var graphicsEnd: AtomicGraphics.CGPoint

    public var start: AtomicGraphics.CGPoint.PlatformValue {
        get { graphicsStart.platformValue }
        set { graphicsStart = .init(platformValue: newValue) }
    }

    public var end: AtomicGraphics.CGPoint.PlatformValue {
        get { graphicsEnd.platformValue }
        set { graphicsEnd = .init(platformValue: newValue) }
    }

    public init(start: AtomicGraphics.CGPoint.PlatformValue = .zero,
                end: AtomicGraphics.CGPoint.PlatformValue = .zero) {
        graphicsStart = .init(platformValue: start)
        graphicsEnd = .init(platformValue: end)
    }
}

/// Box storage container for path references (`SwiftUICore.PathBox`).
open class PathBox: @unchecked Sendable {
    public var path: Path

    public init(path: Path = Path()) {
        self.path = path
    }
}

/// Rasterization configuration options (`SwiftUICore.RasterizationOptions`).
public struct RasterizationOptions: OptionSet, Sendable {
    public let rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    public static let antialiased = RasterizationOptions(rawValue: 1 << 0)
    public static let subpixelPositioning = RasterizationOptions(rawValue: 1 << 1)
    public static let hdr = RasterizationOptions(rawValue: 1 << 2)
}

/// Renderer descriptor for graphics context (`SwiftUICore.Renderer`).
public struct Renderer: Sendable, Equatable {
    public var scale: Double

    public init(scale: Double = 1.0) {
        self.scale = scale
    }
}

// MARK: - Logging & Property Modifiers

/// Diagnostic log descriptor (`SwiftUICore.Log`).
public struct Log: Sendable, Equatable {
    public var category: String

    public init(category: String) {
        self.category = category
    }
}

/// Operating system log category (`SwiftUICore.OSLog`).
public struct OSLog: Sendable, Equatable {
    public var subsystem: String
    public var category: String

    public init(subsystem: String, category: String) {
        self.subsystem = subsystem
        self.category = category
    }
}

/// Property key-value descriptor (`SwiftUICore.Property`).
public struct Property<Value: Sendable>: Sendable {
    public var key: String
    public var value: Value

    public init(key: String, value: Value) {
        self.key = key
        self.value = value
    }
}

/// Generic modifier descriptor (`SwiftUICore.Modifier`).
public struct Modifier: Sendable, Equatable {
    public var identifier: String

    public init(identifier: String) {
        self.identifier = identifier
    }
}

// MARK: - Standard Protocol & Type Extensions

extension MutableCollection {
    /// Swaps two elements in the collection if indices are distinct.
    public mutating func sag_swapFirstAndLast() where Self: BidirectionalCollection {
        guard !isEmpty else { return }
        let firstIdx = startIndex
        let lastIdx = index(before: endIndex)
        if firstIdx != lastIdx {
            swapAt(firstIdx, lastIdx)
        }
    }
}

extension Optional {
    /// Returns true if this optional contains a wrapped value.
    public var isSome: Bool {
        switch self {
        case .some: return true
        case .none: return false
        }
    }
}

extension RangeReplaceableCollection where Element: Equatable {
    /// Appends the element if it is not already present in the collection.
    public mutating func sag_appendIfNotContains(_ element: Element) {
        if !contains(element) {
            append(element)
        }
    }
}
