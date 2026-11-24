import Foundation

/// A mode for rendering symbols with hierarchical, monochrome, multicolor, or palette styling.
public struct SymbolRenderingMode: Equatable, Hashable, Sendable {
    public let identifier: String

    public init(identifier: String) {
        self.identifier = identifier
    }

    /// Renders the symbol with multiple layers having hierarchical opacity.
    public static let hierarchical = SymbolRenderingMode(identifier: "hierarchical")

    /// Renders the symbol as a single monochrome color.
    public static let monochrome = SymbolRenderingMode(identifier: "monochrome")

    /// Renders the symbol with multiple distinct intrinsic colors.
    public static let multicolor = SymbolRenderingMode(identifier: "multicolor")

    /// Renders the symbol with distinct palette colors assigned to layers.
    public static let palette = SymbolRenderingMode(identifier: "palette")
}

/// A mode that governs how colors are applied to individual symbol glyph layers.
public struct SymbolColorRenderingMode: Equatable, Hashable, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    /// The default color rendering behavior for the system symbol.
    public static let automatic = SymbolColorRenderingMode(rawValue: 0)

    /// Forces a single color across all symbol components.
    public static let monochrome = SymbolColorRenderingMode(rawValue: 1)

    /// Uses palette colors assigned per layer.
    public static let palette = SymbolColorRenderingMode(rawValue: 2)
}

/// A mode controlling how variable value percentages or animations affect symbol layers.
public struct SymbolVariableValueMode: Equatable, Hashable, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    /// Animates or renders layers continuously based on the variable value.
    public static let continuous = SymbolVariableValueMode(rawValue: 0)

    /// Renders layers iteratively step-by-step.
    public static let iterative = SymbolVariableValueMode(rawValue: 1)

    /// Ignores the variable value and renders static layers.
    public static let none = SymbolVariableValueMode(rawValue: 2)
}

/// A random-access collection representing the resolved subviews within a custom layout container.
public struct SubviewsCollection: RandomAccessCollection, Sendable {
    public typealias Element = Subview
    public typealias Index = Int
    public typealias SubSequence = SubviewsCollectionSlice

    private let storage: [Subview]

    public init(subviews: [Subview]) {
        self.storage = subviews
    }

    public init(_ slice: SubviewsCollectionSlice) {
        self.storage = Array(slice)
    }

    public var startIndex: Int {
        storage.startIndex
    }

    public var endIndex: Int {
        storage.endIndex
    }

    public subscript(position: Int) -> Subview {
        storage[position]
    }

    public subscript(bounds: Range<Int>) -> SubviewsCollectionSlice {
        SubviewsCollectionSlice(collection: self, bounds: bounds)
    }
}

/// A slice representing a contiguous subrange of a `SubviewsCollection`.
public struct SubviewsCollectionSlice: RandomAccessCollection, Sendable {
    public typealias Element = Subview
    public typealias Index = Int
    public typealias SubSequence = SubviewsCollectionSlice

    private let collection: SubviewsCollection
    private let bounds: Range<Int>

    public init(collection: SubviewsCollection, bounds: Range<Int>) {
        self.collection = collection
        self.bounds = bounds
    }

    public var startIndex: Int {
        bounds.lowerBound
    }

    public var endIndex: Int {
        bounds.upperBound
    }

    public subscript(position: Int) -> Subview {
        precondition(bounds.contains(position), "Index out of bounds in SubviewsCollectionSlice")
        return collection[position]
    }

    public subscript(newBounds: Range<Int>) -> SubviewsCollectionSlice {
        precondition(bounds.lowerBound <= newBounds.lowerBound && newBounds.upperBound <= bounds.upperBound, "Slice range out of bounds")
        return SubviewsCollectionSlice(collection: collection, bounds: newBounds)
    }
}

/// A container view that animates its content through a sequence of keyframes.
public struct KeyframeAnimator<Value: Sendable, Content: View, Keyframes>: View {
    public typealias Body = AnyView

    public let initialValue: Value
    public let repeating: Bool
    private let content: @Sendable (Value) -> Content
    private let keyframes: @Sendable (Value) -> Keyframes

    public init(
        initialValue: Value,
        repeating: Bool = false,
        @ViewBuilder content: @escaping @Sendable (Value) -> Content,
        keyframes: @escaping @Sendable (Value) -> Keyframes
    ) {
        self.initialValue = initialValue
        self.repeating = repeating
        self.content = content
        self.keyframes = keyframes
    }

    public var body: AnyView {
        AnyView(content(initialValue))
    }
}
