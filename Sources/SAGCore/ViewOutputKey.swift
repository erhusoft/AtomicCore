/// A typed key for storing and retrieving an output attribute in ``ViewOutputs`` [?, DISENO-C3 §2].
@_spi(Host) public protocol ViewOutputKey {
    /// The attribute value type produced for this output key.
    associatedtype Value
}
