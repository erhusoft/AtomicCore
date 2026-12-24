import Foundation

// The operations between paths are the ones of Core Graphics.
#if canImport(CoreGraphics)
// MARK: - _ShapeIntersection

/// What is inside of two shapes.
public struct _ShapeIntersection<S1: Shape, S2: Shape>: Shape {
    public var shape1: S1
    public var shape2: S2
    public var eoFill: Bool

    public init(shape1: S1, shape2: S2, eoFill: Bool = false) {
        self.shape1 = shape1
        self.shape2 = shape2
        self.eoFill = eoFill
    }

    public func path(in rect: LayoutRect) -> Path {
        shape1.path(in: rect).intersection(shape2.path(in: rect), eoFill: eoFill)
    }

    public func sizeThatFits(_ proposal: ProposedLayoutSize) -> LayoutSize { shape1.sizeThatFits(proposal) }

    public var animatableData: AnimatablePair<S1.AnimatableData, S2.AnimatableData> {
        get { AnimatablePair(first: shape1.animatableData, second: shape2.animatableData) }
        set { (shape1.animatableData, shape2.animatableData) = (newValue.first, newValue.second) }
    }
}

extension _ShapeIntersection: Sendable where S1: Sendable, S2: Sendable {}
extension _ShapeIntersection: Equatable where S1: Equatable, S2: Equatable {}

// MARK: - _ShapeUnion

/// What is inside of either of two shapes.
public struct _ShapeUnion<S1: Shape, S2: Shape>: Shape {
    public var shape1: S1
    public var shape2: S2
    public var eoFill: Bool

    public init(shape1: S1, shape2: S2, eoFill: Bool = false) {
        self.shape1 = shape1
        self.shape2 = shape2
        self.eoFill = eoFill
    }

    public func path(in rect: LayoutRect) -> Path {
        shape1.path(in: rect).union(shape2.path(in: rect), eoFill: eoFill)
    }

    public func sizeThatFits(_ proposal: ProposedLayoutSize) -> LayoutSize { shape1.sizeThatFits(proposal) }

    public var animatableData: AnimatablePair<S1.AnimatableData, S2.AnimatableData> {
        get { AnimatablePair(first: shape1.animatableData, second: shape2.animatableData) }
        set { (shape1.animatableData, shape2.animatableData) = (newValue.first, newValue.second) }
    }
}

extension _ShapeUnion: Sendable where S1: Sendable, S2: Sendable {}
extension _ShapeUnion: Equatable where S1: Equatable, S2: Equatable {}

// MARK: - _ShapeSubtraction

/// What is inside of a shape and outside of another one.
public struct _ShapeSubtraction<S1: Shape, S2: Shape>: Shape {
    public var shape1: S1
    public var shape2: S2
    public var eoFill: Bool

    public init(shape1: S1, shape2: S2, eoFill: Bool = false) {
        self.shape1 = shape1
        self.shape2 = shape2
        self.eoFill = eoFill
    }

    public func path(in rect: LayoutRect) -> Path {
        shape1.path(in: rect).subtracting(shape2.path(in: rect), eoFill: eoFill)
    }

    public func sizeThatFits(_ proposal: ProposedLayoutSize) -> LayoutSize { shape1.sizeThatFits(proposal) }

    public var animatableData: AnimatablePair<S1.AnimatableData, S2.AnimatableData> {
        get { AnimatablePair(first: shape1.animatableData, second: shape2.animatableData) }
        set { (shape1.animatableData, shape2.animatableData) = (newValue.first, newValue.second) }
    }
}

extension _ShapeSubtraction: Sendable where S1: Sendable, S2: Sendable {}
extension _ShapeSubtraction: Equatable where S1: Equatable, S2: Equatable {}

// MARK: - _ShapeSymmetricDifference

/// What is inside of only one of two shapes.
public struct _ShapeSymmetricDifference<S1: Shape, S2: Shape>: Shape {
    public var shape1: S1
    public var shape2: S2
    public var eoFill: Bool

    public init(shape1: S1, shape2: S2, eoFill: Bool = false) {
        self.shape1 = shape1
        self.shape2 = shape2
        self.eoFill = eoFill
    }

    public func path(in rect: LayoutRect) -> Path {
        shape1.path(in: rect).symmetricDifference(shape2.path(in: rect), eoFill: eoFill)
    }

    public func sizeThatFits(_ proposal: ProposedLayoutSize) -> LayoutSize { shape1.sizeThatFits(proposal) }

    public var animatableData: AnimatablePair<S1.AnimatableData, S2.AnimatableData> {
        get { AnimatablePair(first: shape1.animatableData, second: shape2.animatableData) }
        set { (shape1.animatableData, shape2.animatableData) = (newValue.first, newValue.second) }
    }
}

extension _ShapeSymmetricDifference: Sendable where S1: Sendable, S2: Sendable {}
extension _ShapeSymmetricDifference: Equatable where S1: Equatable, S2: Equatable {}

// MARK: - _ShapeLineIntersection

/// The parts of the line of a shape that are inside of another one.
public struct _ShapeLineIntersection<S1: Shape, S2: Shape>: Shape {
    public var shape1: S1
    public var shape2: S2
    public var eoFill: Bool

    public init(shape1: S1, shape2: S2, eoFill: Bool = false) {
        self.shape1 = shape1
        self.shape2 = shape2
        self.eoFill = eoFill
    }

    public func path(in rect: LayoutRect) -> Path {
        shape1.path(in: rect).lineIntersection(shape2.path(in: rect), eoFill: eoFill)
    }

    public func sizeThatFits(_ proposal: ProposedLayoutSize) -> LayoutSize { shape1.sizeThatFits(proposal) }

    public var animatableData: AnimatablePair<S1.AnimatableData, S2.AnimatableData> {
        get { AnimatablePair(first: shape1.animatableData, second: shape2.animatableData) }
        set { (shape1.animatableData, shape2.animatableData) = (newValue.first, newValue.second) }
    }
}

extension _ShapeLineIntersection: Sendable where S1: Sendable, S2: Sendable {}
extension _ShapeLineIntersection: Equatable where S1: Equatable, S2: Equatable {}

// MARK: - _ShapeLineSubtraction

/// The parts of the line of a shape that are outside of another one.
public struct _ShapeLineSubtraction<S1: Shape, S2: Shape>: Shape {
    public var shape1: S1
    public var shape2: S2
    public var eoFill: Bool

    public init(shape1: S1, shape2: S2, eoFill: Bool = false) {
        self.shape1 = shape1
        self.shape2 = shape2
        self.eoFill = eoFill
    }

    public func path(in rect: LayoutRect) -> Path {
        shape1.path(in: rect).lineSubtraction(shape2.path(in: rect), eoFill: eoFill)
    }

    public func sizeThatFits(_ proposal: ProposedLayoutSize) -> LayoutSize { shape1.sizeThatFits(proposal) }

    public var animatableData: AnimatablePair<S1.AnimatableData, S2.AnimatableData> {
        get { AnimatablePair(first: shape1.animatableData, second: shape2.animatableData) }
        set { (shape1.animatableData, shape2.animatableData) = (newValue.first, newValue.second) }
    }
}

extension _ShapeLineSubtraction: Sendable where S1: Sendable, S2: Sendable {}
extension _ShapeLineSubtraction: Equatable where S1: Equatable, S2: Equatable {}

extension Shape {
    /// What is inside of this shape and of another one.
    nonisolated public func intersection<T: Shape>(_ other: T, eoFill: Bool = false) -> some Shape {
        _ShapeIntersection(shape1: self, shape2: other, eoFill: eoFill)
    }

    /// What is inside of this shape or of another one.
    nonisolated public func union<T: Shape>(_ other: T, eoFill: Bool = false) -> some Shape {
        _ShapeUnion(shape1: self, shape2: other, eoFill: eoFill)
    }

    /// What is inside of this shape and outside of another one.
    nonisolated public func subtracting<T: Shape>(_ other: T, eoFill: Bool = false) -> some Shape {
        _ShapeSubtraction(shape1: self, shape2: other, eoFill: eoFill)
    }

    /// What is inside of only one of this shape and another one.
    nonisolated public func symmetricDifference<T: Shape>(_ other: T, eoFill: Bool = false) -> some Shape {
        _ShapeSymmetricDifference(shape1: self, shape2: other, eoFill: eoFill)
    }

    /// The parts of the line of this shape that are inside of another one.
    nonisolated public func lineIntersection<T: Shape>(_ other: T, eoFill: Bool = false) -> some Shape {
        _ShapeLineIntersection(shape1: self, shape2: other, eoFill: eoFill)
    }

    /// The parts of the line of this shape that are outside of another one.
    nonisolated public func lineSubtraction<T: Shape>(_ other: T, eoFill: Bool = false) -> some Shape {
        _ShapeLineSubtraction(shape1: self, shape2: other, eoFill: eoFill)
    }

    /// The outline of this shape drawn with a line.
    nonisolated public func stroke(style: StrokeStyle) -> some Shape { _StrokedShape(shape: self, style: style) }

    /// The outline of this shape drawn with a line of a width.
    nonisolated public func stroke(lineWidth: CGFloat = 1) -> some Shape {
        _StrokedShape(shape: self, style: StrokeStyle(lineWidth: Double(lineWidth)))
    }
}

// MARK: - _StrokedShape

/// The outline of a shape drawn with a line.
public struct _StrokedShape<S: Shape>: Shape {
    public var shape: S
    public var style: StrokeStyle

    public init(shape: S, style: StrokeStyle) {
        self.shape = shape
        self.style = style
    }

    public func path(in rect: LayoutRect) -> Path {
        shape.path(in: rect).strokedPath(style)
    }

    public func sizeThatFits(_ proposal: ProposedLayoutSize) -> LayoutSize { shape.sizeThatFits(proposal) }

    public var animatableData: AnimatablePair<S.AnimatableData, StrokeStyle.AnimatableData> {
        get { AnimatablePair(first: shape.animatableData, second: style.animatableData) }
        set { (shape.animatableData, style.animatableData) = (newValue.first, newValue.second) }
    }
}

extension _StrokedShape: Sendable where S: Sendable {}
extension _StrokedShape: Equatable where S: Equatable {}
#endif

extension StrokeStyle: Animatable {
    public var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
        get { AnimatablePair(first: lineWidth, second: AnimatablePair(first: miterLimit, second: dashPhase)) }
        set { (lineWidth, miterLimit, dashPhase) = (newValue.first, newValue.second.first, newValue.second.second) }
    }
}

// MARK: - _SizedShape

/// A shape drawn in a size of its own.
public struct _SizedShape<S: Shape>: Shape {
    public var shape: S
    public var size: CGSize
    public var anchor: UnitPoint

    public init(shape: S, size: CGSize, anchor: UnitPoint = .topLeading) {
        self.shape = shape
        self.size = size
        self.anchor = anchor
    }

    public func path(in rect: LayoutRect) -> Path {
        shape.path(in: LayoutRect(x: rect.origin.x + (rect.width - Double(size.width)) * anchor.x,
                                  y: rect.origin.y + (rect.height - Double(size.height)) * anchor.y,
                                  width: Double(size.width), height: Double(size.height)))
    }

    public var animatableData: AnimatablePair<S.AnimatableData, AnimatablePair<Double, Double>> {
        get {
            AnimatablePair(first: shape.animatableData,
                           second: AnimatablePair(first: Double(size.width), second: Double(size.height)))
        }
        set {
            shape.animatableData = newValue.first
            size = CGSize(width: newValue.second.first, height: newValue.second.second)
        }
    }
}

extension _SizedShape: Sendable where S: Sendable {}
extension _SizedShape: Equatable where S: Equatable {}

extension Shape {
    /// This shape drawn in a size of its own.
    nonisolated public func size(_ size: CGSize) -> some Shape { _SizedShape(shape: self, size: size) }

    /// This shape drawn in a size of its own.
    nonisolated public func size(width: CGFloat, height: CGFloat) -> some Shape {
        size(CGSize(width: width, height: height))
    }

    /// This shape drawn in a size of its own, placed by an anchor.
    nonisolated public func size(_ size: CGSize, anchor: UnitPoint) -> some Shape {
        _SizedShape(shape: self, size: size, anchor: anchor)
    }

    /// This shape drawn in a size of its own, placed by an anchor.
    nonisolated public func size(width: CGFloat, height: CGFloat, anchor: UnitPoint) -> some Shape {
        size(CGSize(width: width, height: height), anchor: anchor)
    }

    /// Fills this shape with the foreground style.
    nonisolated public func fill(style: FillStyle = FillStyle()) -> some View {
        fill(ForegroundStyle(), style: style)
    }
}

// MARK: - Shapes by name

extension Shape where Self == Rectangle {
    /// A rectangle.
    public static var rect: Rectangle { Rectangle() }
}

extension Shape where Self == RoundedRectangle {
    /// A rectangle with elliptical corners.
    public static func rect(cornerSize: CGSize, style: RoundedCornerStyle = .continuous) -> Self {
        RoundedRectangle(cornerSize: LayoutSize(width: Double(cornerSize.width), height: Double(cornerSize.height)), style: style)
    }

    /// A rectangle with round corners.
    public static func rect(cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) -> Self {
        RoundedRectangle(cornerRadius: Double(cornerRadius), style: style)
    }
}

extension Shape where Self == UnevenRoundedRectangle {
    /// A rectangle whose corners have a radius each.
    public static func rect(cornerRadii: RectangleCornerRadii, style: RoundedCornerStyle = .continuous) -> Self {
        UnevenRoundedRectangle(cornerRadii: cornerRadii, style: style)
    }

    /// A rectangle whose corners have a radius each.
    public static func rect(
        topLeadingRadius: CGFloat = 0, bottomLeadingRadius: CGFloat = 0, bottomTrailingRadius: CGFloat = 0,
        topTrailingRadius: CGFloat = 0, style: RoundedCornerStyle = .continuous
    ) -> Self {
        UnevenRoundedRectangle(topLeadingRadius: topLeadingRadius, bottomLeadingRadius: bottomLeadingRadius,
                               bottomTrailingRadius: bottomTrailingRadius, topTrailingRadius: topTrailingRadius, style: style)
    }
}

extension Shape where Self == Capsule {
    /// A capsule.
    public static var capsule: Capsule { Capsule() }

    /// A capsule with ends of a style.
    public static func capsule(style: RoundedCornerStyle) -> Self { Capsule(style: style) }
}

extension Shape where Self == Ellipse {
    /// An ellipse.
    public static var ellipse: Ellipse { Ellipse() }
}

extension Shape where Self == Circle {
    /// A circle.
    public static var circle: Circle { Circle() }
}

extension Shape where Self == ContainerRelativeShape {
    /// The shape of the container.
    public static var containerRelative: ContainerRelativeShape { ContainerRelativeShape() }
}

// MARK: - _InsettableBackgroundShapeModifier

/// An internal view modifier applying an insettable shape background with style.
public struct _InsettableBackgroundShapeModifier<S: InsettableShape, Style: ShapeStyle>: _RemoveGlobalActorIsolation, ViewModifier, Sendable where S: Sendable, Style: Sendable {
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
