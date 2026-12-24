import Foundation

// MARK: - _ContainerShapeModifier

/// An internal view modifier configuring a custom shape for container-level clipping or styling.
public struct _ContainerShapeModifier<S: Shape>: _RemoveGlobalActorIsolation, ViewModifier, Sendable where S: Sendable {
    public var shape: S

    public init(shape: S) {
        self.shape = shape
    }

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _ContainerRoundedRectangularShapeModifier

/// An internal view modifier configuring a rounded rectangular container shape.
public struct _ContainerRoundedRectangularShapeModifier: _RemoveGlobalActorIsolation, ViewModifier, Sendable {
    public var shape: RoundedRectangle

    public init(shape: RoundedRectangle) {
        self.shape = shape
    }

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _ContainerValueWritingModifier

/// An internal view modifier attaching values to container child view records.
public struct _ContainerValueWritingModifier<Key, Value: Sendable>: _RemoveGlobalActorIsolation, ViewModifier, Sendable {
    public var key: Key.Type
    public var value: Value

    public init(key: Key.Type, value: Value) {
        self.key = key
        self.value = value
    }

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _ContentShapeKindModifier

/// An internal view modifier defining hit-testing and drag-and-drop shape kinds.
public struct _ContentShapeKindModifier<S: Shape>: _RemoveGlobalActorIsolation, ViewModifier, Sendable where S: Sendable {
    public var shape: S
    public var eoFill: Bool

    public init(shape: S, eoFill: Bool = false) {
        self.shape = shape
        self.eoFill = eoFill
    }

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _ContrastEffect

/// An internal view modifier adjusting contrast of visual content.
public struct _ContrastEffect: _ColorMatrixModifier, Equatable, Sendable {
    public var amount: Double

    public init(amount: Double) {
        self.amount = amount
    }

    public func body(content: Content) -> some View {
        content
    }
}
