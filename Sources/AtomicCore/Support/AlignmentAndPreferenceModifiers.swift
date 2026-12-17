import Foundation

// MARK: - _AlignmentWritingModifier

/// An internal view modifier attaching alignment specifications.
public struct _AlignmentWritingModifier: ViewModifier, Equatable, Sendable {
    public var alignment: Alignment

    public init(alignment: Alignment) {
        self.alignment = alignment
    }

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _AnyAnimatableData

/// A type-erased wrapper around any `VectorArithmetic` animatable data.
public struct _AnyAnimatableData: VectorArithmetic, Sendable {
    private var _value: Double

    public init(_ value: Double = 0) {
        self._value = value
    }

    public init<V: VectorArithmetic>(_ value: V) {
        self._value = value.magnitudeSquared.squareRoot()
    }

    public static var zero: _AnyAnimatableData {
        _AnyAnimatableData(0)
    }

    public var magnitudeSquared: Double {
        _value * _value
    }

    public mutating func scale(by rhs: Double) {
        _value *= rhs
    }

    public static func + (lhs: _AnyAnimatableData, rhs: _AnyAnimatableData) -> _AnyAnimatableData {
        _AnyAnimatableData(lhs._value + rhs._value)
    }

    public static func - (lhs: _AnyAnimatableData, rhs: _AnyAnimatableData) -> _AnyAnimatableData {
        _AnyAnimatableData(lhs._value - rhs._value)
    }

    public static func == (lhs: _AnyAnimatableData, rhs: _AnyAnimatableData) -> Bool {
        lhs._value == rhs._value
    }
}

// MARK: - _BackgroundPreferenceModifier

/// An internal view modifier producing background views based on preference values.
public struct _BackgroundPreferenceModifier<Key: PreferenceKey, BackgroundContent: View>: ViewModifier, Sendable where BackgroundContent: Sendable {
    /// The type is all there is to a key, so it needs no storage.
    public var key: Key.Type { Key.self }
    public var content: BackgroundContent

    public init(key: Key.Type, content: BackgroundContent) {
        self.content = content
    }

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _BindingActionModifier

/// An internal view modifier executing an action on binding state changes.
public struct _BindingActionModifier: ViewModifier, Sendable {
    public var action: @Sendable () -> Void

    public init(action: @escaping @Sendable () -> Void) {
        self.action = action
    }

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _DelayedPreferenceView

/// An internal view wrapping content whose preference propagation is delayed.
public struct _DelayedPreferenceView<Content: View>: View {
    public typealias Body = Content

    public let content: Content

    public init(content: Content) {
        self.content = content
    }

    public var body: Content {
        content
    }
}
