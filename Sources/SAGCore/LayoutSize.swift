/// A measured size in points [O, FASE7 §1 `CGSize` results of `sizeThatFits`]. Foundation is not used.
@_spi(Host) public struct LayoutSize: Equatable, Sendable {
    /// Width in points.
    @_spi(Host) public var width: Double
    /// Height in points.
    @_spi(Host) public var height: Double

    /// Creates a size.
    @_spi(Host) public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }
}
