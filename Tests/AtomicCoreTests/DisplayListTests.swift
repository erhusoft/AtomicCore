import Testing
@_spi(Host) import AtomicCore
import AtomicGraph

@Suite("DisplayListTests")
@MainActor
struct DisplayListTests {
    private struct ContentCutRule: StatefulRule {
        typealias Value = Bool
        let position: Attribute<LayoutPoint>
        let styles: Attribute<Int>

        mutating func updateValue() {
            _ = position.value
            _ = styles.value
            value = context.anyInputsChanged(excluding: [position.erased])
        }
    }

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
        let (position, itemAttr) = graph.rootSubgraph.apply {
            let position = Attribute(value: LayoutPoint(x: 0, y: 0))
            let containerPosition = Attribute(value: LayoutPoint(x: 0, y: 0))
            let view = Attribute(value: 100)
            let styles = Attribute(value: 1)
            let size = Attribute(value: LayoutSize(width: 50, height: 50))
            let environment = Attribute(value: EnvironmentValues())
            let transform = Attribute(value: 0)
            let insets = Attribute(value: LayoutInsets(top: 0, leading: 0, bottom: 0, trailing: 0))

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
            let itemAttr = Attribute(rule)
            return (position, itemAttr)
        }

        let first = itemAttr.value
        #expect(first.identity == 42)
        #expect(first.version.value == 1)
        #expect(first.frame == LayoutPoint(x: 0, y: 0))
        #expect(first.size == LayoutSize(width: 50, height: 50))

        var initialSeed: UInt16 = 0
        itemAttr.mutateBody(as: DisplayListItemRule<Int, Int, Int>.self, invalidating: false) { body in
            initialSeed = body.contentSeed
        }
        #expect(initialSeed == DisplaySeed.of(version: DisplayVersion(value: 1)))

        // Only moving position
        position.value = LayoutPoint(x: 10, y: 20)
        let second = itemAttr.value
        #expect(second.version.value == 2)
        #expect(second.frame == LayoutPoint(x: 10, y: 20))

        // Content seed unchanged!
        var seedAfterMove: UInt16 = 0
        itemAttr.mutateBody(as: DisplayListItemRule<Int, Int, Int>.self, invalidating: false) { body in
            seedAfterMove = body.contentSeed
        }
        #expect(seedAfterMove == initialSeed)
        withExtendedLifetime(graph) {}
    }

    @Test
    func step5ChangingStylesChangesContentSeed() {
        let graph = Graph()
        let versionSource = DisplayVersionSource()
        let (styles, itemAttr) = graph.rootSubgraph.apply {
            let position = Attribute(value: LayoutPoint(x: 0, y: 0))
            let containerPosition = Attribute(value: LayoutPoint(x: 0, y: 0))
            let view = Attribute(value: 100)
            let styles = Attribute(value: 1)
            let size = Attribute(value: LayoutSize(width: 50, height: 50))
            let environment = Attribute(value: EnvironmentValues())
            let transform = Attribute(value: 0)
            let insets = Attribute(value: LayoutInsets(top: 0, leading: 0, bottom: 0, trailing: 0))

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
            let itemAttr = Attribute(rule)
            return (styles, itemAttr)
        }

        _ = itemAttr.value
        var initialSeed: UInt16 = 0
        itemAttr.mutateBody(as: DisplayListItemRule<Int, Int, Int>.self, invalidating: false) { body in
            initialSeed = body.contentSeed
        }

        // Change styles
        styles.value = 2
        let second = itemAttr.value
        #expect(second.version.value == 2)

        var seedAfterStyles: UInt16 = 0
        itemAttr.mutateBody(as: DisplayListItemRule<Int, Int, Int>.self, invalidating: false) { body in
            seedAfterStyles = body.contentSeed
        }
        #expect(seedAfterStyles != initialSeed)
        #expect(seedAfterStyles == DisplaySeed.of(version: DisplayVersion(value: 2)))
        withExtendedLifetime(graph) {}
    }

    @Test
    func step5TwoDistinctHostsDoNotShareCounter() {
        let graph1 = Graph()
        let graph2 = Graph()
        let source1 = DisplayVersionSource()
        let source2 = DisplayVersionSource()

        let (pos1, attr1) = graph1.rootSubgraph.apply {
            let pos1 = Attribute(value: LayoutPoint(x: 0, y: 0))
            let container1 = Attribute(value: LayoutPoint(x: 0, y: 0))
            let view1 = Attribute(value: 1)
            let styles1 = Attribute(value: 1)
            let size1 = Attribute(value: LayoutSize(width: 10, height: 10))
            let env1 = Attribute(value: EnvironmentValues())
            let trans1 = Attribute(value: 0)
            let insets1 = Attribute(value: LayoutInsets(top: 0, leading: 0, bottom: 0, trailing: 0))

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
            let attr1 = Attribute(rule1)
            return (pos1, attr1)
        }

        let attr2 = graph2.rootSubgraph.apply {
            let pos2 = Attribute(value: LayoutPoint(x: 0, y: 0))
            let container2 = Attribute(value: LayoutPoint(x: 0, y: 0))
            let view2 = Attribute(value: 2)
            let styles2 = Attribute(value: 2)
            let size2 = Attribute(value: LayoutSize(width: 20, height: 20))
            let env2 = Attribute(value: EnvironmentValues())
            let trans2 = Attribute(value: 0)
            let insets2 = Attribute(value: LayoutInsets(top: 0, leading: 0, bottom: 0, trailing: 0))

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
            return Attribute(rule2)
        }

        let item1A = attr1.value
        #expect(item1A.version.value == 1)

        pos1.value = LayoutPoint(x: 1, y: 1)
        let item1B = attr1.value
        #expect(item1B.version.value == 2)

        // Host 2 starts fresh at version 1, independent of Host 1
        let item2A = attr2.value
        #expect(item2A.version.value == 1)
        withExtendedLifetime((graph1, graph2)) {}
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
        let (position, styles, rule) = graph.rootSubgraph.apply {
            let position = Attribute(value: LayoutPoint(x: 0, y: 0))
            let styles = Attribute(value: 1)
            let rule = Attribute(ContentCutRule(position: position, styles: styles))
            return (position, styles, rule)
        }
        #expect(rule.value == true)

        position.value = LayoutPoint(x: 5, y: 0)
        #expect(rule.value == false)

        styles.value = 2
        #expect(rule.value == true)
        withExtendedLifetime(graph) {}
    }

    @Test
    func step8StructuredContentInDisplayListItem() {
        let textContent: DisplayListContent = .text(
            string: "Structured SwiftUI",
            fontName: "Segoe UI Variable",
            fontSize: 18.0,
            isBold: true,
            isItalic: false,
            colorRed: 0.1,
            colorGreen: 0.2,
            colorBlue: 0.3,
            colorAlpha: 1.0
        )
        let rectContent: DisplayListContent = .roundedRect(
            cornerRadius: 12.0,
            colorRed: 1.0,
            colorGreen: 0.5,
            colorBlue: 0.0,
            colorAlpha: 0.9
        )
        let imgContent: DisplayListContent = .image(name: "app_logo", bundle: "com.apple", isSystem: false)
        let ellipseContent: DisplayListContent = .ellipse(colorRed: 0.0, colorGreen: 1.0, colorBlue: 0.0, colorAlpha: 1.0)
        let capsuleContent: DisplayListContent = .capsule(colorRed: 0.0, colorGreen: 0.0, colorBlue: 1.0, colorAlpha: 1.0)

        let i1 = DisplayListItem(
            frame: LayoutPoint(x: 10, y: 10),
            size: LayoutSize(width: 200, height: 40),
            version: DisplayVersion(value: 1),
            identity: 101,
            payload: 1,
            content: textContent
        )
        let i2 = DisplayListItem(
            frame: LayoutPoint(x: 10, y: 60),
            size: LayoutSize(width: 100, height: 100),
            version: DisplayVersion(value: 1),
            identity: 102,
            payload: 2,
            content: rectContent
        )
        let i3 = DisplayListItem(
            frame: LayoutPoint(x: 10, y: 170),
            size: LayoutSize(width: 50, height: 50),
            version: DisplayVersion(value: 1),
            identity: 103,
            payload: 3,
            content: imgContent
        )

        let list = DisplayList(items: [i1, i2, i3])
        #expect(list.items.count == 3)
        #expect(list.items[0].content == textContent)
        #expect(list.items[1].content == rectContent)
        #expect(list.items[2].content == imgContent)
        #expect(ellipseContent != capsuleContent)

        // Verificamos que la copia por traslación preserve el contenido estructurado
        let translated = list.translated(by: LayoutPoint(x: 5, y: 5), version: DisplayVersion(value: 2))
        #expect(translated.items[0].content == textContent)
        #expect(translated.items[0].frame.x == 15)
        #expect(translated.items[0].frame.y == 15)
    }

    @Test
    func step9ViewOutputProducesTypedDisplayListContent() {
        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)

        var capturedOutputs: ViewOutputs?
        host.onInstantiateOutputs = { h in
            let text = Text("Hello DisplayList")
            capturedOutputs = h.makeRootView(text) { val, inputs in
                Text._makeView(view: val, inputs: inputs)
            }
        }
        host.instantiateIfNeeded()
        
        guard let outputs = capturedOutputs,
              let displayListAttr = outputs[DisplayListOutputKey.self] else {
            Issue.record("DisplayListOutputKey not produced by Text")
            return
        }
        let list = displayListAttr.value
        #expect(!list.items.isEmpty)
        let first = list.items[0]
        #expect(first.content != nil)
        if case .text(let str, let fontName, let sz, _, _, _, _, _, _) = first.content {
            #expect(str == "Hello DisplayList")
            #expect(fontName == "Segoe UI Variable")
            #expect(sz == bodyTextSize)
        } else {
            Issue.record("Expected .text DisplayListContent")
        }

        // Test _ShapeView<Rectangle, ForegroundStyle> produces .fillRect
        let shapeView = _ShapeView(shape: Rectangle(), style: ForegroundStyle())
        let rectHost = GraphHost(sharedGraph: graph)
        var rectOutputs: ViewOutputs?
        rectHost.onInstantiateOutputs = { h in
            rectOutputs = h.makeRootView(shapeView) { val, inputs in
                _ShapeView<Rectangle, ForegroundStyle>._makeView(view: val, inputs: inputs)
            }
        }
        rectHost.instantiateIfNeeded()

        guard let rOutputs = rectOutputs,
              let rectListAttr = rOutputs[DisplayListOutputKey.self] else {
            Issue.record("DisplayListOutputKey not produced by _ShapeView<Rectangle, ForegroundStyle>")
            return
        }
        let rectList = rectListAttr.value
        #expect(!rectList.items.isEmpty)
        #expect(rectList.items[0].content == DisplayListContent.fillRect(colorRed: 1.0, colorGreen: 1.0, colorBlue: 1.0, colorAlpha: 1.0))

        // Test _ShapeView<Circle, ForegroundStyle> produces .ellipse
        let circleView = _ShapeView(shape: Circle(), style: ForegroundStyle())
        let circleHost = GraphHost(sharedGraph: graph)
        var circleOutputs: ViewOutputs?
        circleHost.onInstantiateOutputs = { h in
            circleOutputs = h.makeRootView(circleView) { val, inputs in
                _ShapeView<Circle, ForegroundStyle>._makeView(view: val, inputs: inputs)
            }
        }
        circleHost.instantiateIfNeeded()

        guard let cOutputs = circleOutputs,
              let circleListAttr = cOutputs[DisplayListOutputKey.self] else {
            Issue.record("DisplayListOutputKey not produced by _ShapeView<Circle, ForegroundStyle>")
            return
        }
        let circleList = circleListAttr.value
        #expect(!circleList.items.isEmpty)
        #expect(circleList.items[0].content == DisplayListContent.ellipse(colorRed: 1.0, colorGreen: 1.0, colorBlue: 1.0, colorAlpha: 1.0))

        // Test _ShapeView<RoundedRectangle, ForegroundStyle> produces .roundedRect
        let roundedView = _ShapeView(shape: RoundedRectangle(cornerRadius: 8.0), style: ForegroundStyle())
        let roundedHost = GraphHost(sharedGraph: graph)
        var roundedOutputs: ViewOutputs?
        roundedHost.onInstantiateOutputs = { h in
            roundedOutputs = h.makeRootView(roundedView) { val, inputs in
                _ShapeView<RoundedRectangle, ForegroundStyle>._makeView(view: val, inputs: inputs)
            }
        }
        roundedHost.instantiateIfNeeded()

        guard let rndOutputs = roundedOutputs,
              let roundedListAttr = rndOutputs[DisplayListOutputKey.self] else {
            Issue.record("DisplayListOutputKey not produced by _ShapeView<RoundedRectangle, ForegroundStyle>")
            return
        }
        let roundedList = roundedListAttr.value
        #expect(!roundedList.items.isEmpty)
        #expect(roundedList.items[0].content == DisplayListContent.roundedRect(cornerRadius: 8.0, colorRed: 1.0, colorGreen: 1.0, colorBlue: 1.0, colorAlpha: 1.0))
        withExtendedLifetime(graph) {}
    }
}
