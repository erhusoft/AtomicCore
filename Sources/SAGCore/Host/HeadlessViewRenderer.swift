/// A renderer with no platform: it only records invalidations on its host and renders the graph without drawing
/// [D2 in DISENO-C10]. It lets the whole core be tested without a window.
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

    /// Renders the graph at `time` and returns what `readOutputs` reads from the host [O, FASE2 §3.1: the update cycle
    /// ends with reading the root outputs].
    @_spi(Host) public func render<Result>(at time: Time, readOutputs: (GraphHost) -> Result) -> Result {
        host.render(at: time, readOutputs: readOutputs)
    }
}
