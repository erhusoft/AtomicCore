import Foundation

// MARK: - _ColorMatrix

/// A 5x5 color transformation matrix.
public struct _ColorMatrix: Equatable, Hashable, Sendable {
    public var m11: Double = 1, m12: Double = 0, m13: Double = 0, m14: Double = 0, m15: Double = 0
    public var m21: Double = 0, m22: Double = 1, m23: Double = 0, m24: Double = 0, m25: Double = 0
    public var m31: Double = 0, m32: Double = 0, m33: Double = 1, m34: Double = 0, m35: Double = 0
    public var m41: Double = 0, m42: Double = 0, m43: Double = 0, m44: Double = 1, m45: Double = 0
    public var m51: Double = 0, m52: Double = 0, m53: Double = 0, m54: Double = 0, m55: Double = 1

    public init() {}

    public static let identity = _ColorMatrix()
}

// MARK: - _ColorMatrixEffect

/// An internal view modifier applying a 5x5 color matrix transformation.
public struct _ColorMatrixEffect: ViewModifier, Equatable, Sendable {
    public var matrix: _ColorMatrix

    public init(matrix: _ColorMatrix) {
        self.matrix = matrix
    }

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _ColorMonochromeEffect

/// An internal view modifier applying monochrome tinting.
public struct _ColorMonochromeEffect: ViewModifier, Equatable, Sendable {
    public var amount: Double
    public var color: Color

    public init(amount: Double, color: Color) {
        self.amount = amount
        self.color = color
    }

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _ColorMultiplyEffect

/// An internal view modifier multiplying layer colors by a given color.
public struct _ColorMultiplyEffect: ViewModifier, Equatable, Sendable {
    public var color: Color

    public init(color: Color) {
        self.color = color
    }

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _CompositingGroupEffect

/// An internal view modifier rendering content into an offscreen buffer before compositing.
public struct _CompositingGroupEffect: ViewModifier, Equatable, Sendable {
    public init() {}

    public func body(content: Content) -> some View {
        content
    }
}
