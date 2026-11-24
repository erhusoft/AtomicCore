import SwiftAttributeGraph

/// Common graph inputs shared across view construction (`SwiftUI._GraphInputs`, 439 base symbols [O, DISENO-FRONTERA §2,
/// DISENO-C3 §1-2]).
///
/// Holds lightweight copies (attribute IDs only) of the host's root `time`, `environment`, and `transaction` attributes
/// [?, DISENO-C3 §1-2]. The exact internal fields of Apple's `_GraphInputs` are [?].
@_spi(Host) public struct GraphInputs {
    /// Root time attribute (`GraphHost.Data.time` [O, FASE2 §1.1, FASE5 §2]).
    public let time: Attribute<Time>

    /// Root environment attribute (`GraphHost.Data.environment` [O, FASE5 §2]).
    public let environment: Attribute<EnvironmentValues>

    /// Root transaction attribute (`GraphHost.Data.transaction` [O, FASE5 §2]).
    public let transaction: Attribute<Transaction>

    /// Weak reference to the originating GraphHost [DISENO-C3 §2].
    @_spi(Host) public weak var host: GraphHost?

    /// Creates `GraphInputs` copying the attribute handles from `host.data` without allocating new graph nodes
    /// [?, DISENO-C3 §2, §6.1].
    @_spi(Host) public init(host: GraphHost) {
        self.time = host.data.time
        self.environment = host.data.environment
        self.transaction = host.data.transaction
        self.host = host
    }

    /// Creates `GraphInputs` with explicit attribute handles.
    @_spi(Host) public init(time: Attribute<Time>, environment: Attribute<EnvironmentValues>, transaction: Attribute<Transaction>, host: GraphHost? = nil) {
        self.time = time
        self.environment = environment
        self.transaction = transaction
        self.host = host
    }
}
