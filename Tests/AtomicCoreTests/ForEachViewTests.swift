import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Probe {
    var setValues: (([String]) -> Void)?
    var setSuffix: ((String) -> Void)?
    var bumpRow: [String: () -> Void] = [:]
}

private struct Listing<Content: View>: _RemoveGlobalActorIsolation, View {
    @State var values: [String]
    @State var suffix = ""
    let probe: Probe
    let content: ([String], String) -> Content

    var body: some View {
        probe.setValues = { values = $0 }
        probe.setSuffix = { suffix = $0 }
        return content(values, suffix)
    }
}

private struct CountingRow: View {
    @State var count = 0
    let name: String
    let probe: Probe
    var body: some View {
        probe.bumpRow[name] = { count += 1 }
        return Text("\(name):\(count)")
    }
}

private struct Item: Identifiable {
    var id: Int
    var title: String
}

private final class Mounted {
    let graph = Graph()
    let host: GraphHost
    private var outputs: ViewOutputs?
    private var frame = 0.0

    init<V: View>(_ view: V) {
        host = GraphHost(sharedGraph: graph)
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

    var strings: [String] {
        items.map { item in
            if case let .text(string, _, _, _, _, _, _, _, _) = item.content { return string }
            return "?"
        }
    }

    var size: LayoutSize {
        render()
        return outputs?[LayoutOutputKey.self]?.value.engine.size(ProposedLayoutSize.unspecified)
            ?? LayoutSize(width: 0, height: 0)
    }
}

private func list(_ probe: Probe, _ values: [String]) -> Mounted {
    Mounted(Listing(values: values, probe: probe) { values, suffix in
        ForEach(values, id: \.self) { Text($0 + suffix) }
    })
}

@Suite(.serialized) @MainActor
 struct ForEachViewTests {
    @Test func drawsOneRowPerElement() {
        #expect(list(Probe(), ["a", "b", "c"]).strings == ["a", "b", "c"])
    }

    @Test func followsInsertionsRemovalsAndReordering() {
        let probe = Probe()
        let view = list(probe, ["a", "b"])
        for values in [["a", "b", "c"], ["c", "a"], [], ["z"], ["z", "y", "x"]] {
            probe.setValues?(values)
            #expect(view.strings == values)
        }
    }

    @Test func rowsFollowStateCapturedByTheContent() {
        let probe = Probe()
        let view = list(probe, ["a", "b"])
        probe.setSuffix?("!")
        #expect(view.strings == ["a!", "b!"])
    }

    @Test func removedRowsReleaseTheirSubgraphs() {
        let probe = Probe()
        let view = list(probe, ["a"])
        let subgraphs = view.graph.liveSubgraphCount
        probe.setValues?(["a", "b", "c"])
        #expect(view.strings.count == 3)
        probe.setValues?(["a"])
        #expect(view.strings.count == 1)
        #expect(view.graph.liveSubgraphCount == subgraphs)
    }

    @Test func rowStateFollowsTheElementIdentity() {
        let probe = Probe()
        let view = Mounted(Listing(values: ["a", "b"], probe: probe) { values, _ in
            ForEach(values, id: \.self) { CountingRow(name: $0, probe: probe) }
        })
        #expect(view.strings == ["a:0", "b:0"])
        probe.bumpRow["b"]?()
        #expect(view.strings == ["a:0", "b:1"])
        probe.setValues?(["b", "c", "a"])
        #expect(view.strings == ["b:1", "c:0", "a:0"])
    }

    @Test func duplicateIdentifiersShowTheFirstElementOnce() {
        #expect(list(Probe(), ["a", "a", "b"]).strings == ["a", "b"])
    }

    @Test func rangeAndIdentifiableData() {
        #expect(Mounted(ForEach(0..<3) { Text("\($0)") }).strings == ["0", "1", "2"])
        let items = [Item(id: 1, title: "one"), Item(id: 2, title: "two")]
        #expect(Mounted(ForEach(items) { Text($0.title) }).strings == ["one", "two"])
    }

    @Test func rowsStackInsideAVerticalStack() {
        let probe = Probe()
        let view = Mounted(Listing(values: ["a"], probe: probe) { values, _ in
            VStack(spacing: 4) { Text("head"); ForEach(values, id: \.self) { Text($0) } }
        })
        probe.setValues?(["a", "b"])
        let items = view.items
        #expect(view.strings == ["head", "a", "b"])
        #expect(items.map(\.frame.y) == items.indices.map { CGFloat($0) * (items[0].size.height + 4) })
    }

    @Test func rowsSitSideBySideInsideAHorizontalStack() {
        let probe = Probe()
        let view = Mounted(Listing(values: ["a"], probe: probe) { values, _ in
            HStack(spacing: 4) { ForEach(values, id: \.self) { Text($0) } }
        })
        probe.setValues?(["a", "b", "c"])
        let items = view.items
        #expect(view.strings == ["a", "b", "c"])
        #expect(items[1].frame.x == items[0].size.width + 4)
        #expect(items[2].frame.x == items[1].frame.x + items[1].size.width + 4)
        #expect(view.size.width == items.map(\.size.width).reduce(8, +))
    }

    @Test func conditionalRowsFollowState() {
        let probe = Probe()
        let view = Mounted(Listing(values: ["a", "b"], probe: probe) { values, suffix in
            ForEach(values, id: \.self) { value in
                if suffix.isEmpty { Text(value) } else { Text(suffix) }
            }
        })
        probe.setSuffix?("?")
        #expect(view.strings == ["?", "?"])
    }

    @Test func gridPlacesCellsInRowsAndColumns() {
        let probe = Probe()
        let view = Mounted(Listing(values: ["a"], probe: probe) { values, _ in
            Grid(horizontalSpacing: 4, verticalSpacing: 6) {
                ForEach(values, id: \.self) { row in
                    GridRow {
                        Text(row).frame(width: 50, height: 30, alignment: .topLeading)
                        Text(row).frame(width: 50, height: 30, alignment: .topLeading)
                    }
                }
            }
        })
        probe.setValues?(["a", "b"])
        #expect(view.strings == ["a", "a", "b", "b"])
        #expect(view.items.map(\.frame.x) == [0, 54, 0, 54])
        #expect(view.items.map(\.frame.y) == [0, 0, 36, 36])
        #expect(view.size == LayoutSize(width: 104, height: 66))
    }
}
