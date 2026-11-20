import Testing
@_spi(Host) import SAGCore
import SwiftAttributeGraph

@Suite("DisplayListTests")
struct DisplayListTests {
    private func item(identity: UInt32, version: Int, x: Double = 0, payload: Int = 0) -> DisplayListItem {
        DisplayListItem(frame: LayoutPoint(x: x, y: 0), size: LayoutSize(width: 1, height: 1),
                        version: DisplayVersion(value: version), identity: identity, payload: payload)
    }

    @Test
    func step1ItemEqualityUsesOnlyIdentityAndVersion() {
        #expect(item(identity: 1, version: 5, x: 0) == item(identity: 1, version: 5, x: 99, payload: 7))
        #expect(item(identity: 1, version: 5) != item(identity: 2, version: 5))
        #expect(item(identity: 1, version: 5) != item(identity: 1, version: 6))
    }

    @Test
    func step1ListEqualityComparesItemsInOrder() {
        let a = DisplayList(items: [item(identity: 1, version: 1), item(identity: 2, version: 1)])
        let b = DisplayList(items: [item(identity: 1, version: 1), item(identity: 2, version: 1)])
        let reordered = DisplayList(items: [item(identity: 2, version: 1), item(identity: 1, version: 1)])
        #expect(a == b)
        #expect(a != reordered)
        #expect(a != DisplayList(items: [item(identity: 1, version: 1)]))
    }

    @Test
    func step1VersionCombineTakesTheMaximum() {
        #expect(DisplayVersion(value: 3).combined(with: DisplayVersion(value: 9)) == DisplayVersion(value: 9))
        #expect(DisplayVersion(value: 9).combined(with: DisplayVersion(value: 3)) == DisplayVersion(value: 9))
    }

    @Test
    func step2SeedFollowsTheMeasuredFormula() {
        #expect(DisplaySeed.of(version: DisplayVersion(value: 0)) == 0)
        // v = 1: ((0 * 33) ^ 1) << 1 | 1 = 3
        #expect(DisplaySeed.of(version: DisplayVersion(value: 1)) == 3)
        #expect(DisplaySeed.of(version: DisplayVersion(value: 77)) % 2 == 1)
    }

    @Test
    func step2InvalidateFlipsTheSeedOnlyWhenNonZero() {
        #expect(DisplaySeed.invalidate(seed: 3) == 0xFFFD)
        #expect(DisplaySeed.invalidate(seed: 0) == 0)
    }

    @Test
    func step3EachHostOwnsItsVersionCounter() {
        let first = DisplayVersionSource()
        let second = DisplayVersionSource()
        #expect(first.next() == DisplayVersion(value: 1))
        #expect(first.next() == DisplayVersion(value: 2))
        #expect(second.next() == DisplayVersion(value: 1))
    }

    @Test
    func step4TranslateMovesFramesAndRaisesVersions() {
        let list = DisplayList(items: [item(identity: 1, version: 2, x: 10), item(identity: 2, version: 9, x: 0)])
        let moved = list.translated(by: LayoutPoint(x: 5, y: 1), version: DisplayVersion(value: 4))
        #expect(moved.items[0].frame == LayoutPoint(x: 15, y: 1))
        #expect(moved.items[0].version == DisplayVersion(value: 4))
        #expect(moved.items[1].version == DisplayVersion(value: 9))
        #expect(list.items[0].frame == LayoutPoint(x: 10, y: 0))
    }

    @Test
    func step6TranslatingTwentyThousandItemsDoesNotRecurse() {
        var items: [DisplayListItem] = []
        items.reserveCapacity(20_000)
        for index in 0..<20_000 {
            items.append(item(identity: UInt32(index), version: 1))
        }
        let moved = DisplayList(items: items).translated(by: LayoutPoint(x: 1, y: 0), version: DisplayVersion(value: 2))
        #expect(moved.items.count == 20_000)
        #expect(moved.items[19_999].frame == LayoutPoint(x: 1, y: 0))
    }

    @Test
    func step7MovingOnlyPositionDoesNotChangeTheContentCut() {
        let graph = Graph()
        let position = graph.makeInput(LayoutPoint(x: 0, y: 0))
        let styles = graph.makeInput(1)
        let rule = graph.makeRule {
            _ = graph.value(of: position)
            _ = graph.value(of: styles)
            return graph.anyInputsChanged(excluding: [position.erased])
        }
        #expect(graph.value(of: rule) == true)

        graph.setValue(LayoutPoint(x: 5, y: 0), for: position)
        #expect(graph.value(of: rule) == false)

        graph.setValue(2, for: styles)
        #expect(graph.value(of: rule) == true)
    }
}
