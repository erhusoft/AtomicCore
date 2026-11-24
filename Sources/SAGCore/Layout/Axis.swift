import Foundation

/// An axis or set of axes along which layout, scrolling, or spacing occurs (`SwiftUI.Axis`).
public enum Axis: Int, CaseIterable, Sendable {
    case horizontal
    case vertical

    /// An efficient set of axes (`SwiftUI.Axis.Set`).
    public struct Set: OptionSet, Sendable {
        public let rawValue: Int

        public init(rawValue: Int) {
            self.rawValue = rawValue
        }

        public static let horizontal = Set(rawValue: 1 << 0)
        public static let vertical = Set(rawValue: 1 << 1)
        public static let all: Set = [.horizontal, .vertical]
    }
}
