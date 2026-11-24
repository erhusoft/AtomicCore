import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(WinCoreGraphics)
import WinCoreGraphics
#endif
import SwiftAttributeGraph

// MARK: - Integer Extensions

extension UInt8 {
    /// Converts to Double representation.
    public func sag_toDouble() -> Double {
        Double(self)
    }
}

extension UInt32 {
    /// Converts to Double representation.
    public func sag_toDouble() -> Double {
        Double(self)
    }
}

extension UInt64 {
    /// Converts to Double representation.
    public func sag_toDouble() -> Double {
        Double(self)
    }
}

// MARK: - Text Attributes & Values

/// Underline style attribute key (`SwiftUICore.UnderlineStyleAttribute`).
public enum UnderlineStyleAttribute: Sendable {}

/// Generic value wrapper container (`SwiftUICore.Value`).
public struct Value<Wrapped: Sendable>: Sendable {
    public var wrapped: Wrapped

    public init(wrapped: Wrapped) {
        self.wrapped = wrapped
    }
}

// MARK: - Internal VTables, Alignment & IO

/// Virtual method table for animatable data operations (`SwiftUICore._AnyAnimatableDataVTable`).
public struct _AnyAnimatableDataVTable: Sendable {
    public init() {}
}

/// Stylistic font alternative descriptor (`SwiftUICore._StylisticAlternative`).
public struct _StylisticAlternative: Sendable, Equatable {
    public var rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }
}

/// Internal pipeline inputs container (`SwiftUICore._Inputs`).
public struct _Inputs: Sendable {
    public init() {}
}

/// Leading alignment guide descriptor (`SwiftUICore._Leading`).
public struct _Leading: Sendable, Equatable {
    public var offset: Double

    public init(offset: Double = 0.0) {
        self.offset = offset
    }
}

/// Internal pipeline outputs container (`SwiftUICore._Outputs`).
public struct _Outputs: Sendable {
    public init() {}
}

/// Internal resolved node descriptor (`SwiftUICore._Resolved`).
public struct _Resolved: Sendable, Equatable {
    public var name: String

    public init(name: String) {
        self.name = name
    }
}
