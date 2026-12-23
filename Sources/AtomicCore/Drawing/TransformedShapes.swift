import Foundation

/// A shape with an applied offset.
@frozen public struct OffsetShape<Content: Shape>: Shape {
    public var shape: Content
    public var offset: CGSize

    @inlinable public init(shape: Content, offset: CGSize) {
        self.shape = shape
        self.offset = offset
    }

    public func path(in rect: LayoutRect) -> Path {
        let shiftedRect = LayoutRect(
            origin: LayoutPoint(x: rect.origin.x + offset.width, y: rect.origin.y + offset.height),
            size: rect.size
        )
        return shape.path(in: shiftedRect)
    }

    public func sizeThatFits(_ proposal: ProposedLayoutSize) -> LayoutSize {
        shape.sizeThatFits(proposal)
    }

    public typealias AnimatableData = AnimatablePair<Content.AnimatableData, AnimatablePair<CGFloat, CGFloat>>

    public var animatableData: AnimatableData {
        get {
            AnimatablePair(first: shape.animatableData, second: AnimatablePair(first: offset.width, second: offset.height))
        }
        set {
            shape.animatableData = newValue.first
            offset = CGSize(width: newValue.second.first, height: newValue.second.second)
        }
    }
}

/// A shape with an applied scale transform.
@frozen public struct ScaledShape<Content: Shape>: Shape {
    public var shape: Content
    public var scale: CGSize
    public var anchor: UnitPoint

    @inlinable public init(shape: Content, scale: CGSize, anchor: UnitPoint = .center) {
        self.shape = shape
        self.scale = scale
        self.anchor = anchor
    }

    public func path(in rect: LayoutRect) -> Path {
        shape.path(in: rect).scaled(x: Double(scale.width), y: Double(scale.height), about: anchor, in: rect)
    }

    /// The scale changes only how the shape is drawn, not the space it takes.
    public func sizeThatFits(_ proposal: ProposedLayoutSize) -> LayoutSize {
        shape.sizeThatFits(proposal)
    }

    public typealias AnimatableData = AnimatablePair<Content.AnimatableData, AnimatablePair<AnimatablePair<CGFloat, CGFloat>, UnitPoint.AnimatableData>>

    public var animatableData: AnimatableData {
        get {
            AnimatablePair(first: shape.animatableData, second: AnimatablePair(first: AnimatablePair(first: scale.width, second: scale.height), second: anchor.animatableData))
        }
        set {
            shape.animatableData = newValue.first
            scale = CGSize(width: newValue.second.first.first, height: newValue.second.first.second)
            anchor.animatableData = newValue.second.second
        }
    }
}

/// A shape transformed by an affine transform.
@frozen public struct TransformedShape<Content: Shape>: Shape {
    public var shape: Content
    public var transform: CGAffineTransform

    @inlinable public init(shape: Content, transform: CGAffineTransform) {
        self.shape = shape
        self.transform = transform
    }

    public func path(in rect: LayoutRect) -> Path {
        shape.path(in: rect).transformed(
            a: Double(transform.a), b: Double(transform.b), c: Double(transform.c), d: Double(transform.d),
            tx: Double(transform.tx), ty: Double(transform.ty)
        )
    }

    public func sizeThatFits(_ proposal: ProposedLayoutSize) -> LayoutSize {
        shape.sizeThatFits(proposal)
    }

    public typealias AnimatableData = Content.AnimatableData

    public var animatableData: Content.AnimatableData {
        get { shape.animatableData }
        set { shape.animatableData = newValue }
    }
}

/// A transition that offsets a view when appearing or disappearing.
public struct OffsetTransition: Equatable, Sendable {
    public var offset: CGSize

    public init(_ offset: CGSize) {
        self.offset = offset
    }

    public init(x: CGFloat = 0, y: CGFloat = 0) {
        self.offset = CGSize(width: x, height: y)
    }
}

/// A transition that scales a view when appearing or disappearing.
public struct ScaleTransition: Equatable, Sendable {
    public var scale: Double
    public var anchor: UnitPoint

    public init(_ scale: Double, anchor: UnitPoint = .center) {
        self.scale = scale
        self.anchor = anchor
    }
}

extension Shape {
    /// Offsets this shape by the specified size.
    @inlinable public func offset(_ offset: CGSize) -> OffsetShape<Self> {
        OffsetShape(shape: self, offset: offset)
    }

    /// Offsets this shape by the specified horizontal and vertical amounts.
    @inlinable public func offset(x: CGFloat = 0, y: CGFloat = 0) -> OffsetShape<Self> {
        OffsetShape(shape: self, offset: CGSize(width: x, height: y))
    }

    /// Scales this shape by the specified size and anchor.
    @inlinable public func scale(x: CGFloat = 1, y: CGFloat = 1, anchor: UnitPoint = .center) -> ScaledShape<Self> {
        ScaledShape(shape: self, scale: CGSize(width: x, height: y), anchor: anchor)
    }

    /// Scales this shape uniformly by the specified factor and anchor.
    @inlinable public func scale(_ scale: CGFloat, anchor: UnitPoint = .center) -> ScaledShape<Self> {
        ScaledShape(shape: self, scale: CGSize(width: scale, height: scale), anchor: anchor)
    }

    /// Transforms this shape by an affine transform.
    @inlinable public func transform(_ transform: CGAffineTransform) -> TransformedShape<Self> {
        TransformedShape(shape: self, transform: transform)
    }
}

// MARK: - Insetting a shape that is moved

extension RotatedShape: InsettableShape where S: InsettableShape {
    /// The shape inset by `amount`, and then turned (`SwiftUI.RotatedShape.inset(by:)`).
    public func inset(by amount: CGFloat) -> RotatedShape<S.InsetShape> {
        RotatedShape<S.InsetShape>(shape: shape.inset(by: amount), angle: angle, anchor: anchor)
    }
}

extension OffsetShape: InsettableShape where Content: InsettableShape {
    /// The shape inset by `amount`, and then moved (`SwiftUI.OffsetShape.inset(by:)`).
    public func inset(by amount: CGFloat) -> OffsetShape<Content.InsetShape> {
        OffsetShape<Content.InsetShape>(shape: shape.inset(by: amount), offset: offset)
    }
}
