import Foundation

/// A key used to look up localized strings.
@frozen public struct LocalizedStringKey: Equatable, ExpressibleByStringInterpolation, Sendable {
    public var key: String

    public init(_ value: String) {
        self.key = value
    }

    public init(stringLiteral value: String) {
        self.key = value
    }

    public init(stringInterpolation: StringInterpolation) {
        self.key = stringInterpolation.output
    }

    public struct StringInterpolation: StringInterpolationProtocol, Sendable {
        public var output: String

        public init(literalCapacity: Int, interpolationCount: Int) {
            self.output = ""
            self.output.reserveCapacity(literalCapacity)
        }

        public mutating func appendLiteral(_ literal: String) {
            output.append(literal)
        }

        public mutating func appendInterpolation(_ string: String) {
            output.append(string)
        }

        public mutating func appendInterpolation<T: CustomStringConvertible>(_ value: T) {
            output.append(value.description)
        }
    }
}
