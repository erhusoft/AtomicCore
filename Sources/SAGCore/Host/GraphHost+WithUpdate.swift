import SwiftAttributeGraph

extension GraphHost {
    /// Runs `body` with the update token cleared, then restores it, so reads inside `body` create no dependency edge
    /// [O, FASE9 §1 #4: `ClearUpdate`/`SetUpdate` around the read; D3 in DISENO-C10]. Apple's `WithUpdate` token is not
    /// measured as an API [?], so this reproduces only the measured clear-and-restore pattern.
    @_spi(Host) public static func withUpdate<T>(_ body: () -> T) -> T {
        let token = Graph.clearUpdate()
        defer { Graph.setUpdate(token) }
        return body()
    }
}
