import struct AtomicGraphics.CGPoint

/// A point in a coordinate space, in points (`SwiftUI.CGPoint` equivalent [O, FASE7 §1 `ViewGeometry` origin]).
public struct LayoutPoint: Equatable, Hashable, Sendable {
    /// Horizontal position.
    public var x: Double
    /// Vertical position.
    public var y: Double

    /// Creates a point.
    public init(x: Double = 0, y: Double = 0) {
        self.x = x
        self.y = y
    }
}

extension LayoutPoint {
    @_spi(Host) public var graphicsPoint: AtomicGraphics.CGPoint {
        .init(x: x, y: y)
    }

    func squaredDistance(to other: LayoutPoint) -> Double {
        graphicsPoint.squaredDistance(to: other.graphicsPoint)
    }
}
