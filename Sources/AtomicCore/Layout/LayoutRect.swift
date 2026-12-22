import struct AtomicGraphics.CGRect
import struct AtomicGraphics.CGPoint

/// A 2D rectangle defined by an origin and a size (`SwiftUI.CGRect` equivalent in pure Core).
public struct LayoutRect: Equatable, Hashable, Sendable {
    public var origin: LayoutPoint
    public var size: LayoutSize

    public init(origin: LayoutPoint = LayoutPoint(x: 0, y: 0), size: LayoutSize) {
        self.origin = origin
        self.size = size
    }

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.origin = LayoutPoint(x: x, y: y)
        self.size = LayoutSize(width: width, height: height)
    }

    public static let zero = LayoutRect(origin: .zero, size: .zero)

    public var minX: Double { origin.x }
    public var minY: Double { origin.y }
    public var maxX: Double { origin.x + size.width }
    public var maxY: Double { origin.y + size.height }
    public var midX: Double { origin.x + size.width / 2 }
    public var midY: Double { origin.y + size.height / 2 }
    public var width: Double { size.width }
    public var height: Double { size.height }

    public var isEmpty: Bool {
        size.width <= 0 || size.height <= 0
    }

    /// What this rectangle and `other` have in common.
    func intersection(_ other: LayoutRect) -> LayoutRect {
        let x = max(minX, other.minX), y = max(minY, other.minY)
        return LayoutRect(x: x, y: y, width: max(0, min(maxX, other.maxX) - x), height: max(0, min(maxY, other.maxY) - y))
    }

    /// Returns a rectangle with its edges adjusted inwards by the specified amounts.
    public func insetBy(dx: Double, dy: Double) -> LayoutRect {
        let rect = AtomicGraphics.CGRect(x: origin.x, y: origin.y, width: size.width, height: size.height)
        let inset = rect.insetBy(dx: dx, dy: dy)
        return LayoutRect(x: inset.origin.x, y: inset.origin.y, width: inset.width, height: inset.height)
    }
}

extension LayoutPoint {
    public static let zero = LayoutPoint(x: 0, y: 0)
}

extension LayoutSize {
    public static let zero = LayoutSize(width: 0, height: 0)
}
