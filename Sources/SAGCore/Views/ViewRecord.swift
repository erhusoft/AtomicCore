import SwiftAttributeGraph

/// The typed record SAGCore keeps for a view attribute in place of Apple's `AGAttribute.info` (see
/// `docs/DISENO-C12-REGISTRO-TIPO-VISTA.md`). It holds the view's type and the attribute of its body.
public struct ViewRecord {
    /// The view type this record describes.
    public let type: Any.Type
    /// The attribute that holds the view's body.
    public let body: AnyAttribute

    public init(type: Any.Type, body: AnyAttribute) {
        self.type = type
        self.body = body
    }

    /// Whether this record describes exactly `viewType`.
    public func matches<V>(_ viewType: V.Type) -> Bool {
        ObjectIdentifier(type) == ObjectIdentifier(viewType)
    }
}
