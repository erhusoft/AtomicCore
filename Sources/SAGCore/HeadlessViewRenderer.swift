/// A renderer with no platform: it only records invalidations on its host [D2 in DISENO-C10]. It lets the whole core be
/// tested without a window.
@_spi(Host) public final class HeadlessViewRenderer: ViewRenderer {
    private let host: GraphHost

    /// Creates a headless renderer over `host`.
    @_spi(Host) public init(host: GraphHost) {
        self.host = host
    }

    /// Forwards the invalidation to the host's `setNeedsUpdate`, which marks the properties and raises `needsUpdate`
    /// without running rules [O, FASE2 §2.1].
    @_spi(Host) public func invalidateProperties(_ values: ViewRendererHostProperties, mayDeferUpdate: Bool) {
        host.setNeedsUpdate(mayDeferUpdate: mayDeferUpdate, values: values)
    }
}
