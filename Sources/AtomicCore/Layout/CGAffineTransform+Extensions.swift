#if canImport(CoreGraphics)
import Foundation
import struct AtomicGraphics.CGAffineTransform

extension AtomicGraphics.CGAffineTransform.PlatformValue {
    // CoreGraphics has the same for Swift: its own go first where both are seen.
    @_disfavoredOverload
    public static var identity: Self {
        AtomicGraphics.CGAffineTransform.identity.platformValue
    }

    @_disfavoredOverload
    public static func == (lhs: Self, rhs: Self) -> Bool {
        AtomicGraphics.CGAffineTransform(platformValue: lhs) == .init(platformValue: rhs)
    }

    @_disfavoredOverload
    public func hash(into hasher: inout Hasher) {
        AtomicGraphics.CGAffineTransform(platformValue: self).hash(into: &hasher)
    }

    @_disfavoredOverload
    public func translatedBy(x: CGFloat, y: CGFloat) -> Self {
        AtomicGraphics.CGAffineTransform(platformValue: self)
            .translatedBy(x: Double(x), y: Double(y)).platformValue
    }

    @_disfavoredOverload
    public func scaledBy(x: CGFloat, y: CGFloat) -> Self {
        AtomicGraphics.CGAffineTransform(platformValue: self)
            .scaledBy(x: Double(x), y: Double(y)).platformValue
    }

    @_disfavoredOverload
    public func rotated(by angle: CGFloat) -> Self {
        AtomicGraphics.CGAffineTransform(platformValue: self).rotated(by: Double(angle)).platformValue
    }
}
#endif
