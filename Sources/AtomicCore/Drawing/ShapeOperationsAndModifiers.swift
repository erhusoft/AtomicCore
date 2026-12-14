import Foundation

// MARK: - _ShapeIntersection

/// An internal shape representing the geometric intersection of two shapes.
public struct _ShapeIntersection<S1: Shape, S2: Shape>: Shape, Sendable where S1: Sendable, S2: Sendable {
    public var shape1: S1
    public var shape2: S2

    public init(shape1: S1, shape2: S2) {
        self.shape1 = shape1
        self.shape2 = shape2
    }

    public func path(in rect: LayoutRect) -> Path {
        var p = shape1.path(in: rect)
        let p2 = shape2.path(in: rect)
        p.addPath(p2)
        return p
    }
}

extension _ShapeIntersection: Equatable where S1: Equatable, S2: Equatable {}

// MARK: - _ShapeUnion

/// An internal shape representing the geometric union of two shapes.
public struct _ShapeUnion<S1: Shape, S2: Shape>: Shape, Sendable where S1: Sendable, S2: Sendable {
    public var shape1: S1
    public var shape2: S2

    public init(shape1: S1, shape2: S2) {
        self.shape1 = shape1
        self.shape2 = shape2
    }

    public func path(in rect: LayoutRect) -> Path {
        var p = shape1.path(in: rect)
        let p2 = shape2.path(in: rect)
        p.addPath(p2)
        return p
    }
}

extension _ShapeUnion: Equatable where S1: Equatable, S2: Equatable {}

// MARK: - _ShapeSubtraction

/// An internal shape representing the geometric subtraction of two shapes.
public struct _ShapeSubtraction<S1: Shape, S2: Shape>: Shape, Sendable where S1: Sendable, S2: Sendable {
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

extension _ShapeSubtraction: Equatable where S1: Equatable, S2: Equatable {}

// MARK: - _ShapeSymmetricDifference

/// An internal shape representing the symmetric difference of two shapes.
public struct _ShapeSymmetricDifference<S1: Shape, S2: Shape>: Shape, Sendable where S1: Sendable, S2: Sendable {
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

extension _ShapeSymmetricDifference: Equatable where S1: Equatable, S2: Equatable {}

// MARK: - _SizedShape

/// An internal shape rendering an inner shape within an explicit fixed size bounding box.
public struct _SizedShape<S: Shape>: Shape, Sendable where S: Sendable {
    public var shape: S
    public var size: CGSize

    public init(shape: S, size: CGSize) {
        self.shape = shape
        self.size = size
    }

    public func path(in rect: LayoutRect) -> Path {
        let drawRect = LayoutRect(origin: rect.origin, size: LayoutSize(width: size.width, height: size.height))
        return shape.path(in: drawRect)
    }
}

extension _SizedShape: Equatable where S: Equatable {}

// MARK: - _StrokedShape

/// An internal shape rendering an inner shape stroked with a `StrokeStyle`.
public struct _StrokedShape<S: Shape>: Shape, Sendable where S: Sendable {
    public var shape: S
    public var style: StrokeStyle

    public init(shape: S, style: StrokeStyle) {
        self.shape = shape
        self.style = style
    }

    public func path(in rect: LayoutRect) -> Path {
        shape.path(in: rect)
    }
}

extension _StrokedShape: Equatable where S: Equatable {}

// MARK: - _InsettableBackgroundShapeModifier

/// An internal view modifier applying an insettable shape background with style.
public struct _InsettableBackgroundShapeModifier<S: InsettableShape, Style: ShapeStyle>: ViewModifier, Sendable where S: Sendable, Style: Sendable {
    public var shape: S
    public var style: Style

    public init(shape: S, style: Style) {
        self.shape = shape
        self.style = style
    }

    public func body(content: Content) -> some View {
        content
    }
}

extension _InsettableBackgroundShapeModifier: Equatable where S: Equatable, Style: Equatable {}
