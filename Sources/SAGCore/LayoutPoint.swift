/// A point in a parent's coordinate space, in points [O, FASE7 §1 `ViewGeometry` origin].
@_spi(Host) public struct LayoutPoint: Equatable, Sendable {
    /// Horizontal position.
    @_spi(Host) public var x: Double
    /// Vertical position.
    @_spi(Host) public var y: Double

    /// Creates a point.
    @_spi(Host) public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}
