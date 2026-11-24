import Foundation

/// A geometry effect that rotates a view in 2D space.
@frozen public struct _RotationEffect: GeometryEffect, Equatable {
    public var angle: Angle
    public var anchor: UnitPoint

    @inlinable public init(angle: Angle, anchor: UnitPoint = .center) {
        self.angle = angle
        self.anchor = anchor
    }

    public func effectValue(size: CGSize) -> ProjectionTransform {
        let rad = CGFloat(angle.radians)
        let ax = size.width * anchor.x
        let ay = size.height * anchor.y

        var t = CGAffineTransform.identity
        t = t.translatedBy(x: ax, y: ay)
        t = t.rotated(by: rad)
        t = t.translatedBy(x: -ax, y: -ay)
        return ProjectionTransform(t)
    }

    public typealias AnimatableData = AnimatablePair<Double, UnitPoint.AnimatableData>

    public var animatableData: AnimatableData {
        get {
            AnimatablePair(first: angle.radians, second: anchor.animatableData)
        }
        set {
            angle = Angle(radians: newValue.first)
            anchor.animatableData = newValue.second
        }
    }

    public static func == (lhs: _RotationEffect, rhs: _RotationEffect) -> Bool {
        lhs.angle == rhs.angle && lhs.anchor == rhs.anchor
    }
}

/// A geometry effect that scales a view in 2D space.
@frozen public struct _ScaleEffect: GeometryEffect, Equatable {
    public var scale: CGSize
    public var anchor: UnitPoint

    @inlinable public init(scale: CGSize, anchor: UnitPoint = .center) {
        self.scale = scale
        self.anchor = anchor
    }

    public func effectValue(size: CGSize) -> ProjectionTransform {
        let ax = size.width * anchor.x
        let ay = size.height * anchor.y

        var t = CGAffineTransform.identity
        t = t.translatedBy(x: ax, y: ay)
        t = t.scaledBy(x: scale.width, y: scale.height)
        t = t.translatedBy(x: -ax, y: -ay)
        return ProjectionTransform(t)
    }

    public typealias AnimatableData = AnimatablePair<AnimatablePair<CGFloat, CGFloat>, UnitPoint.AnimatableData>

    public var animatableData: AnimatableData {
        get {
            AnimatablePair(first: AnimatablePair(first: scale.width, second: scale.height), second: anchor.animatableData)
        }
        set {
            scale = CGSize(width: newValue.first.first, height: newValue.first.second)
            anchor.animatableData = newValue.second
        }
    }

    public static func == (lhs: _ScaleEffect, rhs: _ScaleEffect) -> Bool {
        lhs.scale.width == rhs.scale.width && lhs.scale.height == rhs.scale.height && lhs.anchor == rhs.anchor
    }
}

/// A geometry effect that transforms a view using a 2D affine transform.
@frozen public struct _TransformEffect: GeometryEffect, Equatable {
    public var transform: CGAffineTransform

    @inlinable public init(transform: CGAffineTransform) {
        self.transform = transform
    }

    public func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(transform)
    }

    public typealias AnimatableData = EmptyAnimatableData

    public static func == (lhs: _TransformEffect, rhs: _TransformEffect) -> Bool {
        lhs.transform.a == rhs.transform.a &&
        lhs.transform.b == rhs.transform.b &&
        lhs.transform.c == rhs.transform.c &&
        lhs.transform.d == rhs.transform.d &&
        lhs.transform.tx == rhs.transform.tx &&
        lhs.transform.ty == rhs.transform.ty
    }
}

/// A geometry effect that rotates a view in 3D space with perspective.
@frozen public struct _Rotation3DEffect: GeometryEffect, Equatable {
    public var angle: Angle
    public var axis: (x: CGFloat, y: CGFloat, z: CGFloat)
    public var anchor: UnitPoint
    public var anchorZ: CGFloat
    public var perspective: CGFloat

    public init(
        angle: Angle,
        axis: (x: CGFloat, y: CGFloat, z: CGFloat),
        anchor: UnitPoint = .center,
        anchorZ: CGFloat = 0,
        perspective: CGFloat = 1
    ) {
        self.angle = angle
        self.axis = axis
        self.anchor = anchor
        self.anchorZ = anchorZ
        self.perspective = perspective
    }

    public func effectValue(size: CGSize) -> ProjectionTransform {
        // Simplified projection transform preserving perspective representation
        let rad = CGFloat(angle.radians)
        var t = CGAffineTransform.identity
        t = t.scaledBy(x: cos(rad * axis.y), y: cos(rad * axis.x))
        return ProjectionTransform(t)
    }

    public typealias AnimatableData = Double

    public var animatableData: Double {
        get { angle.radians }
        set { angle = Angle(radians: newValue) }
    }

    public static func == (lhs: _Rotation3DEffect, rhs: _Rotation3DEffect) -> Bool {
        lhs.angle == rhs.angle &&
        lhs.axis.x == rhs.axis.x && lhs.axis.y == rhs.axis.y && lhs.axis.z == rhs.axis.z &&
        lhs.anchor == rhs.anchor &&
        lhs.anchorZ == rhs.anchorZ &&
        lhs.perspective == rhs.perspective
    }
}

/// An effect that shifts the hue of colors rendered by a view.
@frozen public struct _HueRotationEffect: ViewModifier, Equatable, Animatable {
    public typealias Body = Never

    public var angle: Angle

    @inlinable public init(angle: Angle) {
        self.angle = angle
    }

    public var animatableData: Double {
        get { angle.radians }
        set { angle = Angle(radians: newValue) }
    }

    public static func == (lhs: _HueRotationEffect, rhs: _HueRotationEffect) -> Bool {
        lhs.angle == rhs.angle
    }
}
