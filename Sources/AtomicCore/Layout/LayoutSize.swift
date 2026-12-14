/// A measured size in points (`SwiftUI.CGSize` equivalent [O, FASE7 §1 `CGSize` results of `sizeThatFits`]).
public struct LayoutSize: Equatable, Hashable, Sendable {
    /// Width in points.
    public var width: Double
    /// Height in points.
    public var height: Double

    /// Creates a size.
    public init(width: Double = 0, height: Double = 0) {
        self.width = width
        self.height = height
    }
}
