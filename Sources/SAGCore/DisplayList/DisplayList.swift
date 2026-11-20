/// An ordered list of display items [O, FASE8 §1 `DisplayList`]. Equality compares the items in order by identity and
/// version [O, FASE8 §1 `DisplayList.==`].
@_spi(Host) public struct DisplayList: Equatable {
    /// The items, in drawing order.
    @_spi(Host) public var items: [DisplayListItem]

    /// Creates a list from `items`.
    @_spi(Host) public init(items: [DisplayListItem]) {
        self.items = items
    }

    /// Equal when the lists have the same count and their items are equal in order.
    @_spi(Host) public static func == (lhs: DisplayList, rhs: DisplayList) -> Bool {
        guard lhs.items.count == rhs.items.count else { return false }
        for index in lhs.items.indices where lhs.items[index] != rhs.items[index] {
            return false
        }
        return true
    }

    /// A copy with every frame moved by `delta`, and every item's version raised to at least `version` [O, FASE8 §1
    /// `translate(by:version:)`]. The copy is iterative and copy-on-write.
    @_spi(Host) public func translated(by delta: LayoutPoint, version: DisplayVersion) -> DisplayList {
        var moved = self
        for index in moved.items.indices {
            moved.items[index].frame.x += delta.x
            moved.items[index].frame.y += delta.y
            moved.items[index].version = moved.items[index].version.combined(with: version)
        }
        return moved
    }
}
