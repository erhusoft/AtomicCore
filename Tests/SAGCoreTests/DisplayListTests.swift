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
    func step5MovingPositionOnlyIncrementsVersionAndPreservesSeed() {
        let graph = Graph()
        let versionSource = DisplayVersionSource()
        let position = graph.makeInput(LayoutPoint(x: 0, y: 0))
        let containerPosition = graph.makeInput(LayoutPoint(x: 0, y: 0))
        let view = graph.makeInput(100)
        let styles = graph.makeInput(1)
        let size = graph.makeInput(LayoutSize(width: 50, height: 50))
        let environment = graph.makeInput(EnvironmentValues())
        let transform = graph.makeInput(0)
        let insets = graph.makeInput(LayoutInsets(top: 0, leading: 0, bottom: 0, trailing: 0))

        let rule = DisplayListItemRule(
            identity: 42,
            versionSource: versionSource,
            position: position,
            containerPosition: containerPosition,
            view: view,
            styles: styles,
            size: size,
            environment: environment,
            transform: transform,
            insets: insets
        )
        let itemAttr = graph.makeStatefulRule(rule)

        let first = graph.value(of: itemAttr)
        #expect(first.identity == 42)
        #expect(first.version.value == 1)
        #expect(first.frame == LayoutPoint(x: 0, y: 0))
        #expect(first.size == LayoutSize(width: 50, height: 50))

        var initialSeed: UInt16 = 0
        graph.mutateBody(of: itemAttr, as: DisplayListItemRule<Int, Int, Int>.self, invalidating: false) { body in
            initialSeed = body.contentSeed
        }
        #expect(initialSeed == DisplaySeed.of(version: DisplayVersion(value: 1)))

        // Only moving position
        graph.setValue(LayoutPoint(x: 10, y: 20), for: position)
        let second = graph.value(of: itemAttr)
        #expect(second.version.value == 2)
        #expect(second.frame == LayoutPoint(x: 10, y: 20))

        // Content seed unchanged!
        var seedAfterMove: UInt16 = 0
        graph.mutateBody(of: itemAttr, as: DisplayListItemRule<Int, Int, Int>.self, invalidating: false) { body in
            seedAfterMove = body.contentSeed
        }
        #expect(seedAfterMove == initialSeed)
    }

    @Test
    func step5ChangingStylesChangesContentSeed() {
        let graph = Graph()
        let versionSource = DisplayVersionSource()
        let position = graph.makeInput(LayoutPoint(x: 0, y: 0))
        let containerPosition = graph.makeInput(LayoutPoint(x: 0, y: 0))
        let view = graph.makeInput(100)
        let styles = graph.makeInput(1)
        let size = graph.makeInput(LayoutSize(width: 50, height: 50))
        let environment = graph.makeInput(EnvironmentValues())
        let transform = graph.makeInput(0)
        let insets = graph.makeInput(LayoutInsets(top: 0, leading: 0, bottom: 0, trailing: 0))

        let rule = DisplayListItemRule(
            identity: 42,
            versionSource: versionSource,
            position: position,
            containerPosition: containerPosition,
            view: view,
            styles: styles,
            size: size,
            environment: environment,
            transform: transform,
            insets: insets
        )
        let itemAttr = graph.makeStatefulRule(rule)

        _ = graph.value(of: itemAttr)
        var initialSeed: UInt16 = 0
        graph.mutateBody(of: itemAttr, as: DisplayListItemRule<Int, Int, Int>.self, invalidating: false) { body in
            initialSeed = body.contentSeed
        }

        // Change styles
        graph.setValue(2, for: styles)
        let second = graph.value(of: itemAttr)
        #expect(second.version.value == 2)

        var seedAfterStyles: UInt16 = 0
        graph.mutateBody(of: itemAttr, as: DisplayListItemRule<Int, Int, Int>.self, invalidating: false) { body in
            seedAfterStyles = body.contentSeed
        }
        #expect(seedAfterStyles != initialSeed)
        #expect(seedAfterStyles == DisplaySeed.of(version: DisplayVersion(value: 2)))
    }

    @Test
    func step5TwoDistinctHostsDoNotShareCounter() {
        let graph1 = Graph()
        let graph2 = Graph()
        let source1 = DisplayVersionSource()
        let source2 = DisplayVersionSource()

        let pos1 = graph1.makeInput(LayoutPoint(x: 0, y: 0))
        let container1 = graph1.makeInput(LayoutPoint(x: 0, y: 0))
        let view1 = graph1.makeInput(1)
        let styles1 = graph1.makeInput(1)
        let size1 = graph1.makeInput(LayoutSize(width: 10, height: 10))
        let env1 = graph1.makeInput(EnvironmentValues())
        let trans1 = graph1.makeInput(0)
        let insets1 = graph1.makeInput(LayoutInsets(top: 0, leading: 0, bottom: 0, trailing: 0))

        let rule1 = DisplayListItemRule(
            identity: 1,
            versionSource: source1,
            position: pos1,
            containerPosition: container1,
            view: view1,
            styles: styles1,
            size: size1,
            environment: env1,
            transform: trans1,
            insets: insets1
        )
        let attr1 = graph1.makeStatefulRule(rule1)

        let pos2 = graph2.makeInput(LayoutPoint(x: 0, y: 0))
        let container2 = graph2.makeInput(LayoutPoint(x: 0, y: 0))
        let view2 = graph2.makeInput(2)
        let styles2 = graph2.makeInput(2)
        let size2 = graph2.makeInput(LayoutSize(width: 20, height: 20))
        let env2 = graph2.makeInput(EnvironmentValues())
        let trans2 = graph2.makeInput(0)
        let insets2 = graph2.makeInput(LayoutInsets(top: 0, leading: 0, bottom: 0, trailing: 0))

        let rule2 = DisplayListItemRule(
            identity: 2,
            versionSource: source2,
            position: pos2,
            containerPosition: container2,
            view: view2,
            styles: styles2,
            size: size2,
            environment: env2,
            transform: trans2,
            insets: insets2
        )
        let attr2 = graph2.makeStatefulRule(rule2)

        let item1A = graph1.value(of: attr1)
        #expect(item1A.version.value == 1)

        graph1.setValue(LayoutPoint(x: 1, y: 1), for: pos1)
        let item1B = graph1.value(of: attr1)
        #expect(item1B.version.value == 2)

        // Host 2 starts fresh at version 1, independent of Host 1
        let item2A = graph2.value(of: attr2)
        #expect(item2A.version.value == 1)
    }

    @Test
    func step5CopyOnTranslationDoesNotMutateOriginalList() {
        let original = DisplayList(items: [
            item(identity: 1, version: 10, x: 5, payload: 1),
            item(identity: 2, version: 20, x: 15, payload: 2)
        ])
        let translated = original.translated(by: LayoutPoint(x: 10, y: 5), version: DisplayVersion(value: 15))

        // Translated list has moved coordinates and combined versions
        #expect(translated.items[0].frame == LayoutPoint(x: 15, y: 5))
        #expect(translated.items[0].version == DisplayVersion(value: 15))
        #expect(translated.items[1].frame == LayoutPoint(x: 25, y: 5))
        #expect(translated.items[1].version == DisplayVersion(value: 20))

        // Original list remains completely intact (copy on write)
        #expect(original.items[0].frame == LayoutPoint(x: 5, y: 0))
        #expect(original.items[0].version == DisplayVersion(value: 10))
        #expect(original.items[1].frame == LayoutPoint(x: 15, y: 0))
        #expect(original.items[1].version == DisplayVersion(value: 20))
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
