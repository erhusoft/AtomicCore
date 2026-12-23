import Foundation

/// A geometric angle whose value can be accessed either in radians or in degrees.
@frozen public struct Angle: Hashable, Comparable, Animatable, _VectorMath, Sendable {
    public var radians: Double

    @inlinable public var degrees: Double {
        get { radians * (180.0 / .pi) }
        set { radians = newValue * (.pi / 180.0) }
    }

    @inlinable public init() {
        self.radians = 0.0
    }

    @inlinable public init(radians: Double) {
        self.radians = radians
    }

    @inlinable public init(degrees: Double) {
        self.radians = degrees * (.pi / 180.0)
    }

    @inlinable public static func radians(_ radians: Double) -> Angle {
        Angle(radians: radians)
    }

    @inlinable public static func degrees(_ degrees: Double) -> Angle {
        Angle(degrees: degrees)
    }

    public static func < (lhs: Angle, rhs: Angle) -> Bool {
        lhs.radians < rhs.radians
    }

    public var animatableData: Double {
        // Weighed as SwiftUI does, so that what is left to turn counts for something next to sizes in points.
        get { radians * 128 }
        set { radians = newValue / 128 }
    }

    public static let zero = Angle(radians: 0.0)
}
