/// A timestamp in the view graph (`SwiftUI.Time`, seen in `GraphHost.Data.init` and `ViewGraph.updateOutputs(at:)`
/// [O, FASE2 §1.1, §3.2]).
///
/// The internal representation (`seconds: Double`) is provisional [?].
@_spi(Host) public struct Time: Equatable, Hashable, Comparable, Sendable {
    /// Elapsed time in seconds [?].
    @_spi(Host) public var seconds: Double

    /// The zero timestamp (`0.0`).
    @_spi(Host) public static let zero = Time(seconds: 0.0)

    /// Creates a timestamp from a number of seconds.
    @_spi(Host) public init(seconds: Double = 0.0) {
        self.seconds = seconds
    }

    public static func < (lhs: Time, rhs: Time) -> Bool {
        lhs.seconds < rhs.seconds
    }
}
