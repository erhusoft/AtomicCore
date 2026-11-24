import Foundation

// MARK: - _ShapeLineIntersection

/// An internal shape representing the line intersection of two shapes.
public struct _ShapeLineIntersection<S1: Shape, S2: Shape>: Shape, Sendable where S1: Sendable, S2: Sendable {
    public var shape1: S1
    public var shape2: S2

    public init(shape1: S1, shape2: S2) {
        self.shape1 = shape1
        self.shape2 = shape2
    }

    public func path(in rect: LayoutRect) -> Path {
        var p = shape1.path(in: rect)
        p.addPath(shape2.path(in: rect))
        return p
    }
}

extension _ShapeLineIntersection: Equatable where S1: Equatable, S2: Equatable {}

// MARK: - _ShapeLineSubtraction

/// An internal shape representing the line subtraction of two shapes.
public struct _ShapeLineSubtraction<S1: Shape, S2: Shape>: Shape, Sendable where S1: Sendable, S2: Sendable {
    public var shape1: S1
    public var shape2: S2

    public init(shape1: S1, shape2: S2) {
        self.shape1 = shape1
        self.shape2 = shape2
    }

    public func path(in rect: LayoutRect) -> Path {
        shape1.path(in: rect)
    }
}

extension _ShapeLineSubtraction: Equatable where S1: Equatable, S2: Equatable {}

// MARK: - _ShapeStyle_Shape

/// An internal shape style wrapping a concrete shape.
public struct _ShapeStyle_Shape<S: Shape>: ShapeStyle, Shape, Sendable where S: Sendable {
    public var shape: S

    public init(shape: S) {
        self.shape = shape
    }

    public func path(in rect: LayoutRect) -> Path {
        shape.path(in: rect)
    }
}

extension _ShapeStyle_Shape: Equatable where S: Equatable {}

// MARK: - _ShapeStyle_ShapeType

/// An internal shape style representing a shape type reference.
public struct _ShapeStyle_ShapeType<S: Shape>: ShapeStyle, Sendable where S: Sendable {
    public init() {}
}

extension _ShapeStyle_ShapeType: Equatable {}

// MARK: - _OverlayStyleModifier

/// An internal view modifier applying an overlay style with an alignment.
public struct _OverlayStyleModifier<Style: ShapeStyle>: ViewModifier, Sendable where Style: Sendable {
    public var style: Style
    public var alignment: Alignment

    public init(style: Style, alignment: Alignment = .center) {
        self.style = style
        self.alignment = alignment
    }

    public func body(content: Content) -> some View {
        content
    }
}

extension _OverlayStyleModifier: Equatable where Style: Equatable {}

// MARK: - _ScrollClipEffect

/// An internal view modifier clipping scroll view content.
public struct _ScrollClipEffect: ViewModifier, Equatable, Sendable {
    public init() {}

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _MatchedGeometryEffect

/// An internal view modifier defining matched geometry transition parameters.
public struct _MatchedGeometryEffect<ID: Hashable & Sendable>: ViewModifier, Equatable, Sendable {
    public var id: ID
    public var namespace: String

    public init(id: ID, namespace: String) {
        self.id = id
        self.namespace = namespace
    }

    public func body(content: Content) -> some View {
        content
    }
}
