import SwiftAttributeGraph

/// A view type that declares its own stored property names, in declaration order (C12, option B). The names come from
/// the type, not from reflection: Apple's `BodyAccessorRule.metaProperties` is a protocol requirement with a default
/// implementation that goes through witness tables, not `Mirror` (measured in SwiftUICore).
public protocol ViewRecordable {
    static var recordedPropertyNames: [String] { get }
}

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

    /// A record for a view type: its type and the property names the type declares.
    public init<V: ViewRecordable>(view: V.Type, body: AnyAttribute) {
        self.type = V.self
        self.body = body
        self.metaPropertyNames = V.recordedPropertyNames
    }

    /// Whether this record describes exactly `viewType`.
    public func matches<V>(_ viewType: V.Type) -> Bool {
        ObjectIdentifier(type) == ObjectIdentifier(viewType)
    }
}
