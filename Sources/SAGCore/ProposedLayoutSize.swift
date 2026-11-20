/// A proposed size where each dimension may be unspecified (`nil`) [O, FASE7 §3 `ProposedViewSize` fields with nil
/// flags].
@_spi(Host) public struct ProposedLayoutSize: Equatable, Hashable, Sendable {
    /// Proposed width, or `nil` when unspecified.
    @_spi(Host) public var width: Double?
    /// Proposed height, or `nil` when unspecified.
    @_spi(Host) public var height: Double?

    /// Creates a proposal.
    @_spi(Host) public init(width: Double?, height: Double?) {
        self.width = width
        self.height = height
    }
}
