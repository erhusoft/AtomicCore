import Foundation

/// A type that describes values that can be animated (`SwiftUI.Animatable`).
public protocol Animatable {
    /// The type defining the data to animate.
    associatedtype AnimatableData: VectorArithmetic

    /// The data to animate.
    var animatableData: Self.AnimatableData { get set }
}

/// A type that can serve as vector arithmetic data for animatable types (`SwiftUI.VectorArithmetic`).
public protocol VectorArithmetic: AdditiveArithmetic {
    /// Multiplies each component of this value by the given scalar.
    mutating func scale(by rhs: Double)

    /// A magnitude representation of this vector.
    var magnitudeSquared: Double { get }
}

extension VectorArithmetic {
    /// Returns a copy of the vector multiplied by the given scalar.
    @inlinable
    public func scaled(by rhs: Double) -> Self {
        var result = self
        result.scale(by: rhs)
        return result
    }

    /// Interpolates this value towards another value by the given fraction.
    @inlinable
    public mutating func interpolate(towards other: Self, amount: Double) {
        var delta = other - self
        delta.scale(by: amount)
        self += delta
    }

    /// The value `amount` of the way from this one to `other`.
    @inlinable
    public func interpolated(towards other: Self, amount: Double) -> Self {
        var result = self
        result.interpolate(towards: other, amount: amount)
        return result
    }
}

extension Double: VectorArithmetic, Animatable {
    public var animatableData: Double {
        get { self }
        set { self = newValue }
    }

    public mutating func scale(by rhs: Double) {
        self *= rhs
    }

    public var magnitudeSquared: Double {
        self * self
    }
}

extension Float: VectorArithmetic, Animatable {
    public var animatableData: Float {
        get { self }
        set { self = newValue }
    }

    public mutating func scale(by rhs: Double) {
        self *= Float(rhs)
    }

    public var magnitudeSquared: Double {
        Double(self * self)
    }
}

// `CGFloat` is a type of its own in the Foundation of every system: that of CoreGraphics on the Mac, and one of Foundation on
// Windows, where the geometry of AtomicGraphics counts in `Double`.
extension Foundation.CGFloat: VectorArithmetic, Animatable {
    public var animatableData: Foundation.CGFloat {
        get { self }
        set { self = newValue }
    }

    public mutating func scale(by rhs: Double) {
        self *= Foundation.CGFloat(rhs)
    }

    public var magnitudeSquared: Double {
        Double(self * self)
    }
}

/// An empty animatable data type (`SwiftUI.EmptyAnimatableData`).
public struct EmptyAnimatableData: VectorArithmetic, Equatable, Sendable {
    public static var zero: EmptyAnimatableData { EmptyAnimatableData() }

    public init() {}

    public static func + (lhs: EmptyAnimatableData, rhs: EmptyAnimatableData) -> EmptyAnimatableData {
        EmptyAnimatableData()
    }

    public static func - (lhs: EmptyAnimatableData, rhs: EmptyAnimatableData) -> EmptyAnimatableData {
        EmptyAnimatableData()
    }

    public mutating func scale(by rhs: Double) {}

    public var magnitudeSquared: Double { 0 }
}

/// A pair of animatable values (`SwiftUI.AnimatablePair`).
public struct AnimatablePair<First: VectorArithmetic, Second: VectorArithmetic>: VectorArithmetic, Equatable {
    public var first: First
    public var second: Second

    public static var zero: AnimatablePair<First, Second> {
        AnimatablePair(first: .zero, second: .zero)
    }

    public init(first: First, second: Second) {
        self.first = first
        self.second = second
    }

    public init(_ first: First, _ second: Second) {
        self.init(first: first, second: second)
    }

    public static func + (lhs: AnimatablePair, rhs: AnimatablePair) -> AnimatablePair {
        AnimatablePair(first: lhs.first + rhs.first, second: lhs.second + rhs.second)
    }

    public static func - (lhs: AnimatablePair, rhs: AnimatablePair) -> AnimatablePair {
        AnimatablePair(first: lhs.first - rhs.first, second: lhs.second - rhs.second)
    }

    public mutating func scale(by rhs: Double) {
        first.scale(by: rhs)
        second.scale(by: rhs)
    }

    public var magnitudeSquared: Double {
        first.magnitudeSquared + second.magnitudeSquared
    }
}

extension Animatable where AnimatableData == EmptyAnimatableData {
    public var animatableData: EmptyAnimatableData {
        get { EmptyAnimatableData() }
        set {}
    }
}
