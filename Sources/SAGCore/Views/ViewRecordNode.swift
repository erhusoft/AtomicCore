import SwiftAttributeGraph

/// A node of the view-record tree: one ``ViewRecord`` with its identifier, its children, and whether it was removed.
/// Searches skip removed nodes together with their subtrees (C12 step 3).
public final class ViewRecordNode {
    public let record: ViewRecord
    public let identifier: Int
    public var children: [ViewRecordNode] = []
    public var isRemoved = false

    public init(record: ViewRecord, identifier: Int) {
        self.record = record
        self.identifier = identifier
    }

    /// The first live node, starting at `self`, whose record matches `viewType` and whose identifier is `identifier`.
    /// The walk uses an explicit stack, so depth does not depend on recursion.
    public func find<V>(matching viewType: V.Type, identifier: Int) -> ViewRecordNode? {
        var stack: [ViewRecordNode] = [self]
        while let node = stack.popLast() {
            if node.isRemoved { continue }
            if node.identifier == identifier && node.record.matches(viewType) { return node }
            stack.append(contentsOf: node.children.reversed())
        }
        return nil
    }
}
