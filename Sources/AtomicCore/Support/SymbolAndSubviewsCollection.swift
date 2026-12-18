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

private struct SymbolRenderingModeKey: EnvironmentKey {
    static let defaultValue: SymbolRenderingMode? = nil
}

extension EnvironmentValues {
    /// How the symbols inside color their layers; `nil` leaves it to each symbol
    /// (`SwiftUI.EnvironmentValues.symbolRenderingMode`).
    public var symbolRenderingMode: SymbolRenderingMode? {
        get { self[SymbolRenderingModeKey.self] }
        set { self[SymbolRenderingModeKey.self] = newValue }
    }
}

extension View {
    /// Sets how the symbols inside this view color their layers (`SwiftUI.View.symbolRenderingMode(_:)`).
    nonisolated public func symbolRenderingMode(_ mode: SymbolRenderingMode?) -> some View {
        environment(\.symbolRenderingMode, mode)
    }
}

/// How a symbol's layers are filled with their colors (`SwiftUI.SymbolColorRenderingMode`).
public struct SymbolColorRenderingMode: Equatable, Hashable, Sendable {
    enum Kind: Hashable, Sendable { case flat, gradient }
    let kind: Kind

    /// Each layer is one flat color.
    public static let flat = SymbolColorRenderingMode(kind: .flat)
    /// Each layer is a gradient made from its color.
    public static let gradient = SymbolColorRenderingMode(kind: .gradient)
}

/// How a symbol shows its variable value (`SwiftUI.SymbolVariableValueMode`).
public struct SymbolVariableValueMode: Equatable, Hashable, Sendable {
    enum Kind: Hashable, Sendable { case color, draw }
    let kind: Kind

    /// Layers past the value are drawn fainter.
    public static let color = SymbolVariableValueMode(kind: .color)
    /// Layers are drawn only as far as the value goes.
    public static let draw = SymbolVariableValueMode(kind: .draw)
}

private struct SymbolColorRenderingModeKey: EnvironmentKey {
    static let defaultValue: SymbolColorRenderingMode? = nil
}

private struct SymbolVariableValueModeKey: EnvironmentKey {
    static let defaultValue: SymbolVariableValueMode? = nil
}

private struct SymbolVariantsKey: EnvironmentKey {
    static let defaultValue = SymbolVariants.none
}

extension EnvironmentValues {
    /// How symbols fill their layers; `nil` lets each symbol choose (`SwiftUI.EnvironmentValues.symbolColorRenderingMode`).
    public var symbolColorRenderingMode: SymbolColorRenderingMode? {
        get { self[SymbolColorRenderingModeKey.self] }
        set { self[SymbolColorRenderingModeKey.self] = newValue }
    }

    /// How symbols show their variable value (`SwiftUI.EnvironmentValues.symbolVariableValueMode`).
    public var symbolVariableValueMode: SymbolVariableValueMode? {
        get { self[SymbolVariableValueModeKey.self] }
        set { self[SymbolVariableValueModeKey.self] = newValue }
    }

    /// The variants applied to system images (`SwiftUI.EnvironmentValues.symbolVariants`).
    public var symbolVariants: SymbolVariants {
        get { self[SymbolVariantsKey.self] }
        set { self[SymbolVariantsKey.self] = newValue }
    }
}

extension View {
    /// Fills the layers of the symbols inside as `mode` says (`SwiftUI.View.symbolColorRenderingMode(_:)`).
    nonisolated public func symbolColorRenderingMode(_ mode: SymbolColorRenderingMode?) -> some View {
        environment(\.symbolColorRenderingMode, mode)
    }

    /// Shows the variable value of the symbols inside as `mode` says (`SwiftUI.View.symbolVariableValueMode(_:)`).
    nonisolated public func symbolVariableValueMode(_ mode: SymbolVariableValueMode?) -> some View {
        environment(\.symbolVariableValueMode, mode)
    }

    /// Draws the system images inside with `variant`, such as filled or in a circle (`SwiftUI.View.symbolVariant(_:)`).
    nonisolated public func symbolVariant(_ variant: SymbolVariants) -> some View {
        transformEnvironment(\.symbolVariants) { $0.formUnion(variant) }
    }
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

