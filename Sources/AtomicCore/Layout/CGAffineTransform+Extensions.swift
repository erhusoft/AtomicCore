#if canImport(CoreGraphics)
import Foundation
import struct AtomicGraphics.CGAffineTransform

extension AtomicGraphics.CGAffineTransform.PlatformValue {
    public static var identity: Self {
        AtomicGraphics.CGAffineTransform.identity.platformValue
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        AtomicGraphics.CGAffineTransform(platformValue: lhs) == .init(platformValue: rhs)
    }

    public func hash(into hasher: inout Hasher) {
        AtomicGraphics.CGAffineTransform(platformValue: self).hash(into: &hasher)
    }

    public func translatedBy(x: CGFloat, y: CGFloat) -> Self {
        AtomicGraphics.CGAffineTransform(platformValue: self)
            .translatedBy(x: Double(x), y: Double(y)).platformValue
    }

    public func scaledBy(x: CGFloat, y: CGFloat) -> Self {
        AtomicGraphics.CGAffineTransform(platformValue: self)
            .scaledBy(x: Double(x), y: Double(y)).platformValue
    }

    public func rotated(by angle: CGFloat) -> Self {
        AtomicGraphics.CGAffineTransform(platformValue: self).rotated(by: Double(angle)).platformValue
    }
}
#endif
