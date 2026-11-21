import SwiftAttributeGraph

/// A node of the view-record tree: one ``ViewRecord`` with its identifier, its children, and whether it was removed.
/// Searches skip removed nodes together with their subtrees (C12 step 3).
public final class ViewRecordNode {
    public let record: ViewRecord
    public let identifier: Int
    public var children: [ViewRecordNode] = []
    public var isRemoved = false
    /// Called once, before the subgraph frees the record's body (C12 step 6).
    public var willRemove: (() -> Void)?

    public init(record: ViewRecord, identifier: Int) {
        self.record = record
        self.identifier = identifier
    }

    /// Ties this node's lifetime to `subgraph`: when the subgraph is invalidated, the node is marked removed, so searches
    /// skip it (C12 step 4). The body attribute of `record` is freed by the same invalidation.
    public func attach(to subgraph: Subgraph) {
        _ = subgraph.addObserver { [weak self] in
            guard let self, !self.isRemoved else { return }
            self.willRemove?()
            self.isRemoved = true
        }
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
