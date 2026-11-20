/// The renderer contract the core relies on, without platform types [O, FASE2 §1: `ViewRendererHost` is the single
/// caller of `GraphHost.setNeedsUpdate`; D1 in DISENO-C10].
@_spi(Host) public protocol ViewRenderer: AnyObject {
    /// Records that `values` changed. It must not run rules by itself; the work happens in the next render.
    func invalidateProperties(_ values: ViewRendererHostProperties, mayDeferUpdate: Bool)
}
