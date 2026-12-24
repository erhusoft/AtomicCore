import Foundation
import struct AtomicGraphics.CGAffineTransform

/// A 3x3 projective transformation matrix used for 2D perspective and affine transformations.
@frozen public struct ProjectionTransform: Equatable, Sendable {
    public var m11: CGFloat = 1.0, m12: CGFloat = 0.0, m13: CGFloat = 0.0
    public var m21: CGFloat = 0.0, m22: CGFloat = 1.0, m23: CGFloat = 0.0
    public var m31: CGFloat = 0.0, m32: CGFloat = 0.0, m33: CGFloat = 1.0

    @inlinable public init() {}

    @inlinable public init(
        m11: CGFloat, m12: CGFloat, m13: CGFloat,
        m21: CGFloat, m22: CGFloat, m23: CGFloat,
        m31: CGFloat, m32: CGFloat, m33: CGFloat
    ) {
        self.m11 = m11; self.m12 = m12; self.m13 = m13
        self.m21 = m21; self.m22 = m22; self.m23 = m23
        self.m31 = m31; self.m32 = m32; self.m33 = m33
    }

    @inlinable public init(_ m: AtomicGraphics.CGAffineTransform.PlatformValue) {
        self.init(affine: .init(platformValue: m))
    }

    /// Creates a projection transform using portable affine geometry.
    public init(affine m: AtomicGraphics.CGAffineTransform) {
        self.m11 = CGFloat(m.a)
        self.m12 = CGFloat(m.b)
        self.m13 = 0.0
        self.m21 = CGFloat(m.c)
        self.m22 = CGFloat(m.d)
        self.m23 = 0.0
        self.m31 = CGFloat(m.tx)
        self.m32 = CGFloat(m.ty)
        self.m33 = 1.0
    }

    @inlinable public var isIdentity: Bool {
        self == ProjectionTransform()
    }

    @inlinable public var isAffine: Bool {
        m13 == 0 && m23 == 0 && m33 == 1
    }

    func concatenating(_ next: Self) -> Self {
        Self(
            m11: m11 * next.m11 + m12 * next.m21 + m13 * next.m31,
            m12: m11 * next.m12 + m12 * next.m22 + m13 * next.m32,
            m13: m11 * next.m13 + m12 * next.m23 + m13 * next.m33,
            m21: m21 * next.m11 + m22 * next.m21 + m23 * next.m31,
            m22: m21 * next.m12 + m22 * next.m22 + m23 * next.m32,
            m23: m21 * next.m13 + m22 * next.m23 + m23 * next.m33,
            m31: m31 * next.m11 + m32 * next.m21 + m33 * next.m31,
            m32: m31 * next.m12 + m32 * next.m22 + m33 * next.m32,
            m33: m31 * next.m13 + m32 * next.m23 + m33 * next.m33)
    }

    func projected(_ point: LayoutPoint) -> LayoutPoint {
        let x = CGFloat(point.x), y = CGFloat(point.y)
        let depth = x * m13 + y * m23 + m33
        return LayoutPoint(x: Double((x * m11 + y * m21 + m31) / depth),
                           y: Double((x * m12 + y * m22 + m32) / depth))
    }

    public mutating func invert() -> Bool {
        // Determinant of 3x3 matrix
        let det = m11 * (m22 * m33 - m23 * m32) -
                  m12 * (m21 * m33 - m23 * m31) +
                  m13 * (m21 * m32 - m22 * m31)

        guard abs(det) > 1e-12 else { return false }
        let invDet = 1.0 / det

        let n11 = (m22 * m33 - m23 * m32) * invDet
        let n12 = (m13 * m32 - m12 * m33) * invDet
        let n13 = (m12 * m23 - m13 * m22) * invDet

        let n21 = (m23 * m31 - m21 * m33) * invDet
        let n22 = (m11 * m33 - m13 * m31) * invDet
        let n23 = (m13 * m21 - m11 * m23) * invDet

        let n31 = (m21 * m32 - m22 * m31) * invDet
        let n32 = (m12 * m31 - m11 * m32) * invDet
        let n33 = (m11 * m22 - m12 * m21) * invDet

        self.m11 = n11; self.m12 = n12; self.m13 = n13
        self.m21 = n21; self.m22 = n22; self.m23 = n23
        self.m31 = n31; self.m32 = n32; self.m33 = n33
        return true
    }

    public func inverted() -> ProjectionTransform {
        var copy = self
        _ = copy.invert()
        return copy
    }

    public static func == (lhs: ProjectionTransform, rhs: ProjectionTransform) -> Bool {
        lhs.m11 == rhs.m11 && lhs.m12 == rhs.m12 && lhs.m13 == rhs.m13 &&
        lhs.m21 == rhs.m21 && lhs.m22 == rhs.m22 && lhs.m23 == rhs.m23 &&
        lhs.m31 == rhs.m31 && lhs.m32 == rhs.m32 && lhs.m33 == rhs.m33
    }
}

/// An effect that produces a projection transform applied to a view geometry.
public protocol GeometryEffect: _RemoveGlobalActorIsolation, Animatable, ViewModifier where Self.Body == Never {
    func effectValue(size: CGSize) -> ProjectionTransform
    static var _affectsLayout: Bool { get }
}

extension GeometryEffect {
    public static var _affectsLayout: Bool { false }

    public func body(content: Content) -> Never {
        fatalError("GeometryEffect.body cannot be evaluated directly")
    }
}
