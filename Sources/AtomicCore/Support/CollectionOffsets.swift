import Foundation

extension MutableCollection {
    /// Moves the elements at `source` to before the one that is at `destination`, all of them positions before the move
    /// (`SwiftUI.MutableCollection.move(fromOffsets:toOffset:)`).
    public mutating func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        var before: [Element] = [], moved: [Element] = [], after: [Element] = []
        for (offset, element) in enumerated() {
            if source.contains(offset) {
                moved.append(element)
            } else if offset < destination {
                before.append(element)
            } else {
                after.append(element)
            }
        }
        var index = startIndex
        for element in before + moved + after {
            self[index] = element
            formIndex(after: &index)
        }
    }
}

extension RangeReplaceableCollection {
    /// Removes the elements at `offsets` (`SwiftUI.RangeReplaceableCollection.remove(atOffsets:)`).
    public mutating func remove(atOffsets offsets: IndexSet) {
        self = Self(enumerated().lazy.filter { !offsets.contains($0.offset) }.map(\.element))
    }
}
