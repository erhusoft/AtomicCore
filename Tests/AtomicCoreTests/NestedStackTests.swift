import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Probe {
    var toggle: (() -> Void)?
}

private struct Toggled<Content: View>: View {
    @State var on = false
    let probe: Probe
    let content: (Bool) -> Content

    var body: some View {
        probe.toggle = { on.toggle() }
        return content(on)
    }
}

private struct Pair: View {
    var body: some View {
        Text("p1")
        Text("p2")
    }
}

private final class Mounted {
    let host = GraphHost(sharedGraph: Graph())
    private var outputs: ViewOutputs?
    private var frame = 0.0

    init<V: View>(_ view: V) {
        host.onInstantiateOutputs = { [unowned self] h in
            outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        render()
    }

    func render() {
        host.render(at: Time(seconds: frame)) { _ in }
        frame += 0.1
    }

    var items: [DisplayListItem] {
        render()
        return outputs?[DisplayListOutputKey.self]?.value.items ?? []
    }

    /// The position of each text, by its string.
    var positions: [String: LayoutPoint] {
        var result: [String: LayoutPoint] = [:]
        for item in items {
            if case let .text(string, _, _, _, _, _, _, _, _) = item.content { result[string] = item.frame }
        }
        return result
    }

    var size: LayoutSize {
        render()
        return outputs?[LayoutOutputKey.self]?.value.engine.size(ProposedLayoutSize.unspecified)
            ?? LayoutSize(width: 0, height: 0)
    }
}

private func textSize(_ string: String) -> LayoutSize {
    Text(string).sizeThatFits(proposal: ProposedLayoutSize.unspecified)
}

@Suite(.serialized) @MainActor
 struct NestedStackTests {
    @Test func aRowInsideAColumnStaysARow() {
        let view = Mounted(VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: 2) { Text("a"); Text("b") }
            Text("c")
        })
        let p = view.positions
        #expect(p["b"] == LayoutPoint(x: textSize("a").width + 2, y: 0))
        #expect(p["a"] == LayoutPoint(x: 0, y: 0))
        #expect(p["c"] == LayoutPoint(x: 0, y: textSize("a").height + 4))
        #expect(view.size.height == textSize("a").height + 4 + textSize("c").height)
    }

    @Test func aColumnInsideARowStaysAColumn() {
        let p = Mounted(HStack(alignment: .top, spacing: 2) {
            VStack(alignment: .leading, spacing: 4) { Text("a"); Text("b") }
            Text("c")
        }).positions
        #expect(p["b"] == LayoutPoint(x: 0, y: textSize("a").height + 4))
        #expect(p["c"] == LayoutPoint(x: max(textSize("a").width, textSize("b").width) + 2, y: 0))
    }

    @Test func aViewWithSeveralChildrenIsArrangedByItsStack() {
        let column = Mounted(VStack(alignment: .leading, spacing: 4) { Pair(); Text("z") }).positions
        #expect(column["p2"]?.y == textSize("p1").height + 4)
        #expect(column["z"]?.y == 2 * (textSize("p1").height + 4))
        let row = Mounted(HStack(alignment: .top, spacing: 4) { Group { Text("a"); Text("b") } }).positions
        #expect(row["b"] == LayoutPoint(x: textSize("a").width + 4, y: 0))
    }

    @Test func rowsNextToAViewDoNotOverlap() {
        let p = Mounted(HStack(alignment: .top, spacing: 2) {
            Text("head")
            ForEach(["a", "b"], id: \.self) { Text($0) }
        }).positions
        #expect(p["a"]?.x == textSize("head").width + 2)
        #expect(p["b"]?.x == textSize("head").width + 2 + textSize("a").width + 2)
    }

    @Test func paddingIsPartOfTheBlock() {
        let p = Mounted(VStack(alignment: .leading, spacing: 4) { Text("a").padding(10); Text("b") }).positions
        #expect(p["b"]?.y == textSize("a").height + 20 + 4)
    }

    @Test func anAbsentViewTakesNoSpace() {
        let probe = Probe()
        let view = Mounted(Toggled(probe: probe) { on in
            VStack(alignment: .leading, spacing: 4) {
                Text("a")
                if on { Text("b") }
                Text("c")
            }
        })
        let step = textSize("a").height + 4
        #expect(view.positions["c"]?.y == step)
        #expect(view.size.height == step + textSize("c").height)
        probe.toggle?()
        #expect(view.positions["c"]?.y == 2 * step)
        probe.toggle?()
        #expect(view.positions["c"]?.y == step)
    }

    @Test func overlaidViewsDoNotInheritTheStack() {
        let p = Mounted(VStack { ZStack { Text("a"); Text("b") } }).positions
        #expect(p["a"] == p["b"])
    }
}
