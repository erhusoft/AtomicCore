/// A proposed size where each dimension may be unspecified (`nil`) (`SwiftUI.ProposedViewSize` [O, FASE7 §3 `ProposedViewSize`]).
public struct ProposedLayoutSize: Equatable, Hashable, Sendable {
    /// Proposed width, or `nil` when unspecified.
    public var width: Double?
    /// Proposed height, or `nil` when unspecified.
    public var height: Double?

    /// Creates a proposal.
    public init(width: Double? = nil, height: Double? = nil) {
        self.width = width
        self.height = height
    }

    public static let unspecified = ProposedLayoutSize(width: nil, height: nil)
    public static let infinity = ProposedLayoutSize(width: .infinity, height: .infinity)
    public static let zero = ProposedLayoutSize(width: 0, height: 0)

    /// Returns a layout size with any unspecified dimension replaced by the given default or 0.
    public func replacingUnspecifiedDimensions(by size: LayoutSize = .zero) -> LayoutSize {
        LayoutSize(
            width: width ?? size.width,
            height: height ?? size.height
        )
    }
}
