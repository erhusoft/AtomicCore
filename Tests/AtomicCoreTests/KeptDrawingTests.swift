import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

/// What nodes draw is kept while neither they nor what is around them change.
@Suite(.serialized) @MainActor struct KeptDrawingTests {
    private final class Count { var value = 0 }

    /// A display list made of a node, that is worked out again when `change` is.
    private final class Drawn {
        let graph = Graph()
        let change: Attribute<Int>
        let list: Attribute<DisplayList>

        init(_ body: @escaping (Int) -> [DisplayListItem]) {
            let root = graph.rootSubgraph
            let change = root.apply { Attribute(value: 0) }
            self.change = change
            list = makeDisplayListOutput(in: root) { body(change.value) }
            _ = list.value
        }

        func again() -> [DisplayListItem] {
            change.value += 1
            return list.value.items
        }
    }

    private func item(_ frame: LayoutRect, width: Double = 1) -> DisplayListItem {
        DisplayListItem(frame: frame.origin, size: LayoutSize(width: width, height: 1), version: DisplayVersion(value: 1),
                        identity: 1, payload: 0, content: .fillRect(colorRed: 0, colorGreen: 0, colorBlue: 0, colorAlpha: 1))
    }

    private func leaf(_ count: Count, _ width: @escaping () -> Double = { 1 }) -> LayoutEngineBox {
        LayoutEngineBox(measure: { _ in LayoutSize(width: 10, height: 10) }, draw: { frame in
            count.value += 1
            return [item(frame, width: width())]
        })
    }

    private let place = LayoutRect(x: 0, y: 0, width: 10, height: 10)

    @Test func whatDoesNotChangeIsNotDrawnAgain() {
        let count = Count(), node = leaf(count)
        let drawn = Drawn { _ in node.items(in: place) }
        for _ in 0..<5 { #expect(drawn.again().count == 1) }
        // The second time is when it is known to be drawn in the same place.
        #expect(count.value == 2)
    }

    @Test func whatIsMovedIsDrawnAgain() {
        let count = Count(), node = leaf(count)
        let drawn = Drawn { step in node.items(in: LayoutRect(x: Double(step), y: 0, width: 10, height: 10)) }
        for step in 1..<5 { #expect(Double(drawn.again()[0].frame.x) == Double(step)) }
        #expect(count.value == 5)
    }

    @Test func whatReadsSomethingWhileItIsDrawnFollowsIt() {
        let count = Count(), graph = Graph()
        let width = graph.rootSubgraph.apply { Attribute(value: 1.0) }
        let node = leaf(count) { width.value }
        let list = makeDisplayListOutput(in: graph.rootSubgraph) { node.items(in: LayoutRect(x: 0, y: 0, width: 10, height: 10)) }
        for step in 1..<5 {
            width.value = Double(step)
            #expect(Double(list.value.items[0].size.width) == Double(step))
        }
    }

    @Test func onlyWhatHoldsAChangeIsDrawnAgain() {
        let still = Count(), moving = Count(), beside = leaf(still)
        let drawn = Drawn { step in
            let changing = leaf(moving) { Double(step) }
            let line = StackNode.engine(children: [beside, changing], arrangement: .row(spacing: { 0 }, alignment: { .center }))
            _ = line.size(.unspecified)
            return line.items(in: LayoutRect(x: 0, y: 0, width: 20, height: 10))
        }
        for step in 1..<6 { #expect(drawn.again().map { Double($0.size.width) } == [1, Double(step)]) }
        #expect(still.value == 2)
        #expect(moving.value == 6)
    }

    @Test func aNamedSpaceThatMovesIsFollowed() {
        let count = Count(), node = leaf(count)
        let drawn = Drawn { step in
            var spaces = DrawingCoordinateSpaces()
            spaces.root.x = Double(step / 3)
            return DrawingCoordinateSpaces.$current.withValue(spaces) { node.items(in: place) }
        }
        for _ in 0..<5 { _ = drawn.again() }
        // Twice where it was at first, and once after it moved.
        #expect(count.value == 3)
    }

    @Test func aKeptNodeThatTranslatesReusesItsItems() {
        let count = Count(), node = leaf(count)
        let drawn = Drawn { step in
            let x = step < 2 ? 0.0 : Double(step - 1) * 10.0
            return node.items(in: LayoutRect(x: x, y: 0, width: 10, height: 10))
        }
        _ = drawn.again()
        for step in 2..<6 {
            let items = drawn.again()
            #expect(Double(items[0].frame.x) == Double(step - 1) * 10.0)
        }
        #expect(count.value == 2)
    }

    @Test func aKeptNodeThatDependsOnOriginRedrawsWhenMoved() {
        let count = Count()
        let node = LayoutEngineBox(measure: { _ in LayoutSize(width: 10, height: 10) }, draw: { frame in
            LayoutEngineBox.markDependsOnOrigin()
            count.value += 1
            return [item(frame, width: max(1, frame.origin.x))]
        })
        let drawn = Drawn { step in
            let x = step < 2 ? 0.0 : Double(step - 1) * 10.0
            return node.items(in: LayoutRect(x: x, y: 0, width: 10, height: 10))
        }
        _ = drawn.again()
        for step in 2..<6 {
            let items = drawn.again()
            #expect(Double(items[0].frame.x) == Double(step - 1) * 10.0)
            #expect(Double(items[0].size.width) == Double(step - 1) * 10.0)
        }
        #expect(count.value == 6)
    }
}
