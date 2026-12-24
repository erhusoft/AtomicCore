import Foundation

/// A protocol providing vector arithmetic operations for animatable values.
public protocol _VectorMath: Animatable {}

extension _VectorMath {
    /// The magnitude of the vector value.
    @inlinable
    public var magnitude: Double {
        animatableData.magnitudeSquared.squareRoot()
    }

    /// Negates the animatable data of this vector.
    @inlinable
    public mutating func negate() {
        animatableData = .zero - animatableData
    }

    /// Returns the negated vector.
    @inlinable
    public static prefix func - (operand: Self) -> Self {
        var result = operand
        result.negate()
        return result
    }

    /// Adds the rhs animatable data to lhs.
    @inlinable
    public static func += (lhs: inout Self, rhs: Self) {
        lhs.animatableData += rhs.animatableData
    }

    /// Returns the sum of two vectors.
    @inlinable
    public static func + (lhs: Self, rhs: Self) -> Self {
        var result = lhs
        result += rhs
        return result
    }

    /// Subtracts the rhs animatable data from lhs.
    @inlinable
    public static func -= (lhs: inout Self, rhs: Self) {
        lhs.animatableData -= rhs.animatableData
    }

    /// Returns the difference of two vectors.
    @inlinable
    public static func - (lhs: Self, rhs: Self) -> Self {
        var result = lhs
        result -= rhs
        return result
    }

    /// Scales the vector by a scalar factor.
    @inlinable
    public static func *= (lhs: inout Self, rhs: Double) {
        lhs.animatableData.scale(by: rhs)
    }

    /// Returns the vector scaled by a scalar factor.
    @inlinable
    public static func * (lhs: Self, rhs: Double) -> Self {
        var result = lhs
        result *= rhs
        return result
    }

    /// Divides the vector by a scalar factor.
    @inlinable
    public static func /= (lhs: inout Self, rhs: Double) {
        lhs *= (1.0 / rhs)
    }

    /// Returns the vector divided by a scalar factor.
    @inlinable
    public static func / (lhs: Self, rhs: Double) -> Self {
        var result = lhs
        result /= rhs
        return result
    }
}

/// A key for storing and retrieving custom view traits in the view hierarchy.
public protocol _ViewTraitKey {
    associatedtype Value
    /// The default value for the view trait key.
    static var defaultValue: Self.Value { get }
}

/// A view modifier that writes a view trait value into the view outputs.
@frozen
public struct _TraitWritingModifier<Trait: _ViewTraitKey>: _RemoveGlobalActorIsolation, ViewModifier {
    public typealias Body = Never

    /// The trait value being assigned.
    public let value: Trait.Value

    @inlinable
    public init(value: Trait.Value) {
        self.value = value
    }
}

/// A view modifier that conditionally writes a view trait value.
@frozen
public struct _ConditionalTraitWritingModifier<Trait: _ViewTraitKey>: _RemoveGlobalActorIsolation, ViewModifier {
    public typealias Body = Never

    /// The trait value being assigned.
    public var value: Trait.Value

    /// Whether writing the trait is currently active.
    public var isEnabled: Bool

    @inlinable
    public init(traitKey: Trait.Type = Trait.self, value: Trait.Value, isEnabled: Bool) {
        self.value = value
        self.isEnabled = isEnabled
    }
}

nonisolated extension View {
    /// Sets a view trait for the receiver view.
    @inlinable
    public func _trait<K: _ViewTraitKey>(_ key: K.Type, _ value: K.Value) -> some View {
        modifier(_TraitWritingModifier<K>(value: value))
    }

    /// Sets a view trait conditionally for the receiver view.
    @inlinable
    public func _trait<K: _ViewTraitKey>(_ key: K.Type = K.self, _ value: K.Value, isEnabled: Bool) -> some View {
        modifier(_ConditionalTraitWritingModifier<K>(value: value, isEnabled: isEnabled))
    }
}

/// A type representing a preference for text variant resolution.
public protocol TextVariantPreference {
    var _preference: _TextVariantPreference<Self> { get }
}

/// Internal wrapper for text variant preference resolution.
public struct _TextVariantPreference<Preference: TextVariantPreference>: Sendable {
    public init() {}
}

/// A text variant preference using fixed presentation.
public struct FixedTextVariant: TextVariantPreference, Sendable {
    public var _preference: _TextVariantPreference<FixedTextVariant> {
        _TextVariantPreference<FixedTextVariant>()
    }

    public init() {}
}

/// A text variant preference depending on size.
public struct SizeDependentTextVariant: TextVariantPreference, Sendable {
    public var _preference: _TextVariantPreference<SizeDependentTextVariant> {
        _TextVariantPreference<SizeDependentTextVariant>()
    }

    public init() {}
}

extension TextVariantPreference where Self == FixedTextVariant {
    /// A fixed text variant.
    public static var fixed: FixedTextVariant {
        FixedTextVariant()
    }
}

extension TextVariantPreference where Self == SizeDependentTextVariant {
    /// A size-dependent text variant.
    public static var sizeDependent: SizeDependentTextVariant {
        SizeDependentTextVariant()
    }
}

/// Information describing the localization origin of a text string.
public enum _LocalizationInfo: Equatable, Sendable {
    case none
    case verbatim(String)
    case localized(key: String, tableName: String? = nil, bundle: Bundle? = nil, hasFormatting: Bool = false)

    public static func == (a: _LocalizationInfo, b: _LocalizationInfo) -> Bool {
        switch (a, b) {
        case (.none, .none):
            return true
        case (.verbatim(let s1), .verbatim(let s2)):
            return s1 == s2
        case (.localized(let k1, let t1, let b1, let f1), .localized(let k2, let t2, let b2, let f2)):
            return k1 == k2 && t1 == t2 && b1 == b2 && f1 == f2
        default:
            return false
        }
    }
}

/// A composite collection of animatable values parameterized by pack expansion.
@available(macOS 14.0, iOS 17.0, tvOS 17.0, watchOS 10.0, *)
@frozen
public struct AnimatableValues<each Value: VectorArithmetic>: VectorArithmetic {
    /// The wrapped tuple of animatable values.
    public var value: (repeat each Value)

    @inlinable
    public init(_ value: repeat each Value) {
        self.value = (repeat each value)
    }

    @inlinable
    public init(_ _valueType: repeat (each Value).Type) {
        self.value = (repeat (each _valueType).zero)
    }

    @inlinable
    public static var zero: AnimatableValues<repeat each Value> {
        AnimatableValues(repeat (each Value).zero)
    }

    @inlinable
    public static func += (lhs: inout AnimatableValues<repeat each Value>, rhs: AnimatableValues<repeat each Value>) {
        lhs = AnimatableValues(repeat each lhs.value + each rhs.value)
    }

    @inlinable
    public static func -= (lhs: inout AnimatableValues<repeat each Value>, rhs: AnimatableValues<repeat each Value>) {
        lhs = AnimatableValues(repeat each lhs.value - each rhs.value)
    }

    @inlinable
    public static func + (lhs: AnimatableValues<repeat each Value>, rhs: AnimatableValues<repeat each Value>) -> AnimatableValues<repeat each Value> {
        AnimatableValues(repeat each lhs.value + each rhs.value)
    }

    @inlinable
    public static func - (lhs: AnimatableValues<repeat each Value>, rhs: AnimatableValues<repeat each Value>) -> AnimatableValues<repeat each Value> {
        AnimatableValues(repeat each lhs.value - each rhs.value)
    }

    @inlinable
    public mutating func scale(by rhs: Double) {
        value = (repeat (each value).scaled(by: rhs))
    }

    @inlinable
    public var magnitudeSquared: Double {
        var ret: Double = 0.0
        for v in repeat each value {
            ret += v.magnitudeSquared
        }
        return ret
    }

    public static func == (lhs: AnimatableValues<repeat each Value>, rhs: AnimatableValues<repeat each Value>) -> Bool {
        for (l, r) in repeat (each lhs.value, each rhs.value) {
            if l != r {
                return false
            }
        }
        return true
    }
}
