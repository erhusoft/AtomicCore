import Foundation
#if canImport(CoreFoundation)
import CoreFoundation
#endif

#if canImport(CoreGraphics)
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(WinCoreGraphics)
import WinCoreGraphics
#endif
#endif

extension CGAffineTransform {
    public static var identity: CGAffineTransform {
        CGAffineTransform(a: 1, b: 0, c: 0, d: 1, tx: 0, ty: 0)
    }

    public static func == (lhs: CGAffineTransform, rhs: CGAffineTransform) -> Bool {
        lhs.a == rhs.a && lhs.b == rhs.b && lhs.c == rhs.c && lhs.d == rhs.d && lhs.tx == rhs.tx && lhs.ty == rhs.ty
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(a)
        hasher.combine(b)
        hasher.combine(c)
        hasher.combine(d)
        hasher.combine(tx)
        hasher.combine(ty)
    }

    public func translatedBy(x: CGFloat, y: CGFloat) -> CGAffineTransform {
        CGAffineTransform(
            a: a,
            b: b,
            c: c,
            d: d,
            tx: tx + a * x + c * y,
            ty: ty + b * x + d * y
        )
    }

    public func scaledBy(x sx: CGFloat, y sy: CGFloat) -> CGAffineTransform {
        CGAffineTransform(
            a: a * sx,
            b: b * sx,
            c: c * sy,
            d: d * sy,
            tx: tx,
            ty: ty
        )
    }

    public func rotated(by angle: CGFloat) -> CGAffineTransform {
        let cosA = cos(angle)
        let sinA = sin(angle)
        return CGAffineTransform(
            a: a * cosA + c * sinA,
            b: b * cosA + d * sinA,
            c: c * cosA - a * sinA,
            d: d * cosA - b * sinA,
            tx: tx,
            ty: ty
        )
    }
}
