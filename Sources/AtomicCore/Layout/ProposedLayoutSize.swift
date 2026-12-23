import Foundation
/// A proposed size where each dimension may be unspecified (`nil`) (`SwiftUI.ProposedViewSize` [O, FASE7 §3 `ProposedViewSize`]).
public struct ProposedViewSize: Equatable, Hashable, Sendable {
    /// Proposed width, or `nil` when unspecified.
    public var width: CGFloat?
    /// Proposed height, or `nil` when unspecified.
    public var height: CGFloat?

    /// Creates a proposal.
    public init(width: CGFloat? = nil, height: CGFloat? = nil) {
        self.width = width
        self.height = height
    }

    public static let unspecified = ProposedViewSize(width: nil, height: nil)
    public static let infinity = ProposedViewSize(width: .infinity, height: .infinity)
    public static let zero = ProposedViewSize(width: 0, height: 0)

    /// Returns a layout size with any unspecified dimension replaced by the given default or 0.
    public func replacingUnspecifiedDimensions(by size: LayoutSize = .zero) -> LayoutSize {
        LayoutSize(
            width: width ?? size.width,
            height: height ?? size.height
        )
    }
}

public typealias ProposedLayoutSize = ProposedViewSize

extension ProposedViewSize {
    /// The proposal of exactly that size.
    public init(_ size: LayoutSize) { self.init(width: size.width, height: size.height) }
    public init(size: LayoutSize) { self.init(size) }
}
