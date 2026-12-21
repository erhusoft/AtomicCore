import Foundation
import struct AtomicGraphics.CGAffineTransform

/// How a view and what is in it are turned, resized or moved where they are drawn. Its parts are kept apart so that
/// a change between two of them can be drawn step by step.
public struct _ViewTransform: Equatable, Sendable {
    /// In radians, clockwise on screen.
    public var angle = 0.0
    public var scaleX = 1.0
    public var scaleY = 1.0
    /// The point that stays put when turning or resizing, in unit coordinates of the view.
    public var anchorX = 0.5
    public var anchorY = 0.5
    /// A further transform, in the coordinates of the view.
    public var a = 1.0
    public var b = 0.0
    public var c = 0.0
    public var d = 1.0
    public var tx = 0.0
    public var ty = 0.0
    var projective: ProjectionTransform?
    /// Marks a geometry group: no change to the drawing, but the views inside that do not move on their own follow
    /// the group as it moves.
    public var isGeometryGroup = false

    public init() {}

    /// The transform of the drawing for a view at `origin` of `size`.
    func affine(origin: LayoutPoint, size: LayoutSize) -> AtomicGraphics.CGAffineTransform {
        // A size of nothing cannot be undone to find what was clicked, and cannot be told from a very small one.
        func visible(_ scale: Double) -> Double {
            abs(scale) < 0.001 ? 0.001 : scale
        }
        let anchor = LayoutPoint(x: anchorX * size.width, y: anchorY * size.height)
        let local = AtomicGraphics.CGAffineTransform(translationX: -anchor.x, y: -anchor.y)
            .concatenating(AtomicGraphics.CGAffineTransform(scaleX: visible(scaleX), y: visible(scaleY)))
            .concatenating(AtomicGraphics.CGAffineTransform(rotationAngle: angle))
            .concatenating(AtomicGraphics.CGAffineTransform(translationX: anchor.x, y: anchor.y))
            .concatenating(AtomicGraphics.CGAffineTransform(a: a, b: b, c: c, d: d, tx: tx, ty: ty))
        return AtomicGraphics.CGAffineTransform(translationX: -origin.x, y: -origin.y)
            .concatenating(local)
            .concatenating(AtomicGraphics.CGAffineTransform(translationX: origin.x, y: origin.y))
    }

    func matrix(origin: LayoutPoint, size: LayoutSize) -> ProjectionTransform {
        if let projective {
            return ProjectionTransform(affine: .init(translationX: -origin.x, y: -origin.y))
                .concatenating(projective)
                .concatenating(ProjectionTransform(affine: .init(translationX: origin.x, y: origin.y)))
        }
        return ProjectionTransform(affine: affine(origin: origin, size: size))
    }

    func blended(with other: _ViewTransform, _ progress: Double) -> _ViewTransform {
        var result = other
        let paths: [WritableKeyPath<_ViewTransform, Double>] = [
            \.angle, \.scaleX, \.scaleY, \.anchorX, \.anchorY, \.a, \.b, \.c, \.d, \.tx, \.ty,
        ]
        for path in paths {
            result[keyPath: path] = self[keyPath: path] + (other[keyPath: path] - self[keyPath: path]) * progress
        }
        if let first = projective, let second = other.projective {
            var blend = second
            let entries: [WritableKeyPath<ProjectionTransform, CGFloat>] = [
                \.m11, \.m12, \.m13, \.m21, \.m22, \.m23, \.m31, \.m32, \.m33,
            ]
            for entry in entries {
                blend[keyPath: entry] = first[keyPath: entry] + (second[keyPath: entry] - first[keyPath: entry]) * progress
            }
            result.projective = blend
        }
        return result
    }
}
