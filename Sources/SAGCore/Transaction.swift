/// Minimal transaction value for the root `GraphHost.Data.$transaction` input [O, FASE2 §1.1, FASE5 §2].
///
/// In Apple's SwiftUICore, `Transaction` wraps a `PropertyList` [O, FASE5 §1 `compareLists` in `asyncTransaction`].
/// Its full key storage is deferred to C4/C8 [?].
public struct Transaction: Equatable, Sendable {
    /// Provisional transaction identifier / seed for C1 host tests [?].
    @_spi(Host) public var id: Int

    /// Whether animations are disabled in this transaction [?].
    public var disablesAnimations: Bool

    /// Creates an empty transaction.
    public init(id: Int = 0, disablesAnimations: Bool = false) {
        self.id = id
        self.disablesAnimations = disablesAnimations
    }
}
