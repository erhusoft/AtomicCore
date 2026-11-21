import SwiftAttributeGraph

/// The typed record SAGCore keeps for a view attribute in place of Apple's `AGAttribute.info` (see
/// `docs/DISENO-C12-REGISTRO-TIPO-VISTA.md`). It holds the view's type, the attribute of its body, and the names of its
/// stored properties in declaration order.
public struct ViewRecord {
    /// The view type this record describes.
    public let type: Any.Type
    /// The attribute that holds the view's body.
    public let body: AnyAttribute
    /// The names of the view's stored properties, in declaration order (`metaProperties`). Empty when the record was
    /// made from a type alone.
    public let metaPropertyNames: [String]

    public init(type: Any.Type, body: AnyAttribute) {
        self.type = type
        self.body = body
        self.metaPropertyNames = []
    }

    /// A record for a view value: its type and its stored property names, read with `Mirror`.
    public init<V>(view: V, body: AnyAttribute) {
        self.type = V.self
        self.body = body
        self.metaPropertyNames = Mirror(reflecting: view).children.compactMap { $0.label }
    }

    /// Whether this record describes exactly `viewType`.
    public func matches<V>(_ viewType: V.Type) -> Bool {
        ObjectIdentifier(type) == ObjectIdentifier(viewType)
    }
}
