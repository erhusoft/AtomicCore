/// A mutation applied to a ``GraphHost`` during a synchronous or asynchronous transaction (`SwiftUI.GraphMutation`
/// protocol in Apple's SwiftUICore, used by `GraphHost.asyncTransaction<A: GraphMutation>(_:id:mutation:style:)` and
/// `GraphHost.graphInvalidation(from:)` with `EmptyGraphMutation` [O, DISENO §1.4, FASE2 §1.3, §2.3]).
///
/// The exact protocol requirements in Apple's binary are [?].
@_spi(Host) public protocol GraphMutation {
    /// Applies the mutation to `host`.
    func apply(to host: GraphHost)
}

/// A no-op graph mutation (`SwiftUI.EmptyGraphMutation`, enqueued by `GraphHost.graphInvalidation(from:)`
/// [O, FASE2 §1.3]).
@_spi(Host) public struct EmptyGraphMutation: GraphMutation, Sendable {
    /// Creates an empty graph mutation.
    @_spi(Host) public init() {}

    @_spi(Host) public func apply(to host: GraphHost) {}
}

/// A closure-backed ``GraphMutation`` for queuing state or input writes into ``GraphHost``.
@_spi(Host) public struct ClosureGraphMutation: GraphMutation {
    private let body: (GraphHost) -> Void

    /// Creates a mutation that runs `body` when applied to a ``GraphHost``.
    @_spi(Host) public init(_ body: @escaping (GraphHost) -> Void) {
        self.body = body
    }

    @_spi(Host) public func apply(to host: GraphHost) {
        body(host)
    }
}
