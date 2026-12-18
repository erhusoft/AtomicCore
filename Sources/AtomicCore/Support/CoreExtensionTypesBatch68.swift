import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(AtomicGraphics)
import AtomicGraphics
#endif
import AtomicGraph

// MARK: - Resolved Visual Descriptors

/// Resolved image representation (`SwiftUICore.ResolvedImage`).
public struct ResolvedImage: Sendable, Equatable {
    public var name: String
    public var size: CGSize

    public init(name: String, size: CGSize = .zero) {
        self.name = name
        self.size = size
    }
}

/// Resolved symbol descriptor (`SwiftUICore.ResolvedSymbol`).
public struct ResolvedSymbol: Sendable, Equatable {
    public var systemName: String

    public init(systemName: String) {
        self.systemName = systemName
    }
}

/// Resolved text descriptor (`SwiftUICore.ResolvedText`).
public struct ResolvedText: Sendable, Equatable {
    public var string: String

    public init(string: String) {
        self.string = string
    }
}

// MARK: - Text Runs, Attributes & Styles

/// Text layout run representation (`SwiftUICore.Run`).
public struct Run: Sendable, Equatable {
    public var text: String
    public var count: Int

    public init(text: String, count: Int) {
        self.text = text
        self.count = count
    }
}

/// Slice of a text run (`SwiftUICore.RunSlice`).
public struct RunSlice: Sendable, Equatable {
    public var startIndex: Int
    public var endIndex: Int

    public init(startIndex: Int, endIndex: Int) {
        self.startIndex = startIndex
        self.endIndex = endIndex
    }
}

/// Strikethrough style attribute key (`SwiftUICore.StrikethroughStyleAttribute`).
public enum StrikethroughStyleAttribute: Sendable {}

/// String interpolation wrapper (`SwiftUICore.StringInterpolation`).
public struct StringInterpolation: Sendable {
    public var literalCapacity: Int
    public var interpolationCount: Int

    public init(literalCapacity: Int = 0, interpolationCount: Int = 0) {
        self.literalCapacity = literalCapacity
        self.interpolationCount = interpolationCount
    }
}

/// Text style wrapper (`SwiftUICore.TextStyle`).
public struct TextStyle: Sendable {
    public var font: Font?

    public init(font: Font? = nil) {
        self.font = font
    }
}

// MARK: - Geometry & Paths

/// Stroked path geometry representation (`SwiftUICore.StrokedPath`).
public struct StrokedPath: Sendable {
    public var path: Path
    public var lineWidth: Double

    public init(path: Path, lineWidth: Double = 1.0) {
        self.path = path
        self.lineWidth = lineWidth
    }
}

/// Trimmed path geometry representation (`SwiftUICore.TrimmedPath`).
public struct TrimmedPath: Sendable {
    public var path: Path
    public var from: Double
    public var to: Double

    public init(path: Path, from: Double, to: Double) {
        self.path = path
        self.from = from
        self.to = to
    }
}

/// Gradient stop representation (`SwiftUICore.Stop`).
public struct Stop: Sendable, Equatable {
    public var color: Color
    public var location: Double

    public init(color: Color, location: Double) {
        self.color = color
        self.location = location
    }
}

/// Generic style container (`SwiftUICore.Style`).
public struct Style: Sendable, Equatable {
    public var name: String

    public init(name: String) {
        self.name = name
    }
}

// MARK: - Utilities, Diagnostics & Storage

/// Stopwatch diagnostic timer (`SwiftUICore.Stopwatch`).
public struct Stopwatch: Sendable {
    private let start: ContinuousClock.Instant

    public init() {
        self.start = ContinuousClock.now
    }

    public var elapsedTime: Double {
        let elapsed = ContinuousClock.now - start
        return Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) * 1e-18
    }
}

/// Diagnostic tracker (`SwiftUICore.Tracker`).
public struct Tracker: Sendable, Equatable {
    public var name: String

    public init(name: String) {
        self.name = name
    }
}

/// Source origin identifier (`SwiftUICore.Source`).
public struct Source: Sendable, Equatable {
    public var origin: String

    public init(origin: String) {
        self.origin = origin
    }
}

/// Raw byte storage buffer container (`SwiftUICore.Storage`).
public struct Storage: Sendable, Equatable {
    public var bytesCount: Int

    public init(bytesCount: Int) {
        self.bytesCount = bytesCount
    }
}

/// Tree structure container (`SwiftUICore.Tree`).
public struct Tree<Root: Sendable>: Sendable {
    public var root: Root

    public init(root: Root) {
        self.root = root
    }
}

/// Tuple definition descriptor (`SwiftUICore.TupleDefinition`).
public struct TupleDefinition: Sendable, Equatable {
    public var arity: Int

    public init(arity: Int) {
        self.arity = arity
    }
}

/// Trait key for tag values (`SwiftUICore.TagValueTraitKey`).
public struct TagValueTraitKey<V: Sendable>: _ViewTraitKey {
    public static var defaultValue: V? { nil }
}

/// Safe area padding view modifier (`SwiftUICore.SafeAreaPaddingModifier`).
public struct SafeAreaPaddingModifier: ViewModifier, Sendable {
    public typealias Body = Never

    public var insets: EdgeInsets

    public init(insets: EdgeInsets) {
        self.insets = insets
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, owner: inputs.owner) { child in
            let insets = value.value.insets
            return SafeArea.padding(child, by: LayoutInsets(
                top: insets.top, leading: insets.leading, bottom: insets.bottom, trailing: insets.trailing))
        }
        return outputs
    }
}

/// Internal timer wrapper (`SwiftUICore.Timer`).
public struct Timer: Sendable, Equatable {
    public var interval: Double

    public init(interval: Double) {
        self.interval = interval
    }
}

// MARK: - Extensions on Standard Types

extension Set {
    /// Inserts element if absent, removes it if present.
    public mutating func sag_toggle(_ element: Element) {
        if contains(element) {
            remove(element)
        } else {
            insert(element)
        }
    }
}

extension UInt {
    /// Converts to Double representation.
    public func sag_toDouble() -> Double {
        Double(self)
    }
}

extension UInt16 {
    /// Converts to Double representation.
    public func sag_toDouble() -> Double {
        Double(self)
    }
}
