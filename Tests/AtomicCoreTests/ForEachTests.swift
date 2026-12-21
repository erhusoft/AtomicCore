import Testing
@_spi(Host) @testable import AtomicCore
import AtomicGraph

@Suite("ForEachTests")
@MainActor
struct ForEachTests {
    struct Item: Identifiable, Equatable {
        let id: Int
        let name: String
    }

    struct ItemView: View {
        let item: Item
        var body: Never { fatalError("leaf") }

        nonisolated static func _makeView(
            view: _GraphValue<ItemView>,
            inputs: _ViewInputs
        ) -> _ViewOutputs {
            _ViewOutputs()
        }
    }

    @Test
    func forEachWithIdentifiableData() {
        let items = [Item(id: 1, name: "First"), Item(id: 2, name: "Second")]
        let forEach = ForEach(items) { item in
            ItemView(item: item)
        }

        #expect(forEach.data.count == 2)
        #expect(forEach.idGenerator != nil)
    }

    @Test
    func forEachWithExplicitKeyPath() {
        let names = ["Alice", "Bob", "Charlie"]
        let forEach = ForEach(names, id: \.self) { name in
            ItemView(item: Item(id: name.count, name: name))
        }

        #expect(forEach.data.count == 3)
    }

    @Test
    func forEachWithIntegerRange() {
        let forEach = ForEach(0..<5) { index in
            ItemView(item: Item(id: index, name: "Row \(index)"))
        }

        #expect(forEach.data.count == 5)
    }

    @Test
    func forEachDynamicContainerLifecycle() {
        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)
        let root = host.data.rootSubgraph

        let base = GraphInputs(host: host)
        let inputs = _ViewInputs(base: base, owner: root)

        var createdIDs: [Int] = []
        let container = DynamicContainer<Int>(
            graph: graph,
            parent: root,
            inputs: inputs
        ) { id, childInputs in
            createdIDs.append(id)
            return _ViewOutputs()
        }

        container.update(ids: [1, 2, 3])
        #expect(container.items.count == 3)
        #expect(createdIDs == [1, 2, 3])

        // Reordering does not recreate existing items
        createdIDs.removeAll()
        container.update(ids: [3, 1, 2])
        #expect(container.items.map(\.id) == [3, 1, 2])
        #expect(createdIDs.isEmpty)
    }
}
