import Foundation

// MARK: - _GeometryActionModifier

/// An internal view modifier executing an action with a `GeometryProxy`.
public struct _GeometryActionModifier: _RemoveGlobalActorIsolation, ViewModifier {
    public var action: (GeometryProxy) -> Void

    public init(action: @escaping (GeometryProxy) -> Void) {
        self.action = action
    }

    public func body(content: Content) -> some View {
        content
    }
}

extension _GeometryActionModifier: @unchecked Sendable {}

// MARK: - _GeometryActionModifier2

/// An internal secondary variant of the geometry action view modifier.
public struct _GeometryActionModifier2: _RemoveGlobalActorIsolation, ViewModifier {
    public var action: (GeometryProxy) -> Void

    public init(action: @escaping (GeometryProxy) -> Void) {
        self.action = action
    }

    public func body(content: Content) -> some View {
        content
    }
}

extension _GeometryActionModifier2: @unchecked Sendable {}

// MARK: - _GeometryGroupEffect

/// An internal view modifier isolating a view and its descendants into a local geometry group.
public struct _GeometryGroupEffect: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    public typealias Body = Never

    public init() {}
}

// MARK: - _HSpacer

/// An internal view representing a horizontal spacer.
public struct _HSpacer: _RemoveGlobalActorIsolation, View, Equatable, Sendable {
    public var minLength: CGFloat?

    public init(minLength: CGFloat? = nil) {
        self.minLength = minLength
    }

    public var body: some View {
        Spacer(minLength: minLength)
    }
}

// MARK: - _VSpacer

/// An internal view representing a vertical spacer.
public struct _VSpacer: _RemoveGlobalActorIsolation, View, Equatable, Sendable {
    public var minLength: CGFloat?

    public init(minLength: CGFloat? = nil) {
        self.minLength = minLength
    }

    public var body: some View {
        Spacer(minLength: minLength)
    }
}

// MARK: - _TextBaselineRelativeSpacer

/// An internal view spacer positioned relative to text baselines.
public struct _TextBaselineRelativeSpacer: _RemoveGlobalActorIsolation, View, Equatable, Sendable {
    public var baselineDistance: CGFloat
    public var direction: VerticalEdge

    public init(baselineDistance: CGFloat, direction: VerticalEdge = .bottom) {
        self.baselineDistance = baselineDistance
        self.direction = direction
    }

    public var body: some View {
        Spacer(minLength: Double(baselineDistance))
    }
}
