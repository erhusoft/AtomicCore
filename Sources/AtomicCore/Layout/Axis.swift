import Foundation

/// An axis or set of axes along which layout, scrolling, or spacing occurs (`SwiftUI.Axis`).
public enum Axis: Int8, CaseIterable, Sendable {
    case horizontal
    case vertical

    /// An efficient set of axes (`SwiftUI.Axis.Set`).
    public struct Set: OptionSet, Sendable {
        public let rawValue: Int8

        public init(rawValue: Int8) {
            self.rawValue = rawValue
        }

        public init(_ axis: Axis) { self = axis == .horizontal ? .horizontal : .vertical }

        public static let horizontal = Set(rawValue: 1 << 0)
        public static let vertical = Set(rawValue: 1 << 1)
        public static let all: Set = [.horizontal, .vertical]
    }
}

extension Axis: CustomStringConvertible {
    public var description: String { self == .horizontal ? "horizontal" : "vertical" }
}
