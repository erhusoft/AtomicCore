/// Insets around a child, in points [O, FASE7 §1 `_PaddingLayout`; the edge values are plain numbers here].
@_spi(Host) public struct LayoutInsets: Equatable, Sendable {
    /// Top inset.
    @_spi(Host) public var top: Double
    /// Leading inset.
    @_spi(Host) public var leading: Double
    /// Bottom inset.
    @_spi(Host) public var bottom: Double
    /// Trailing inset.
    @_spi(Host) public var trailing: Double

    /// Creates insets for each edge.
    @_spi(Host) public init(top: Double, leading: Double, bottom: Double, trailing: Double) {
        self.top = top
        self.leading = leading
        self.bottom = bottom
        self.trailing = trailing
    }

    /// Total horizontal inset (`leading + trailing`).
    @_spi(Host) public var horizontal: Double { leading + trailing }

    /// Total vertical inset (`top + bottom`).
    @_spi(Host) public var vertical: Double { top + bottom }
}
