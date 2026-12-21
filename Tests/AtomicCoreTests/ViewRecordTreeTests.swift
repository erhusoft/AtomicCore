import Testing
@_spi(Host) import AtomicCore
import AtomicGraph

@Suite("ViewRecordTreeTests")
@MainActor
struct ViewRecordTreeTests {
    private struct Button: Equatable, ViewRecordable {
        static var recordedPropertyNames: [String] { ["title"] }; var title: String }
    private struct Toggle: Equatable, ViewRecordable {
        static var recordedPropertyNames: [String] { ["isOn"] }; var isOn: Bool }

    /// C12 step 3 (§5 test 3): the search starts at a root, finds the record with the given type and identifier, and does
    /// not enter subtrees that were removed.
    @Test
    func findIdentifierSearchesFromTheRootAndSkipsRemovedSubtrees() {
        let graph = Graph()
        let body = graph.rootSubgraph.apply { Attribute(value: 0) }.erased
        let root = ViewRecordNode(record: ViewRecord(type: Button.self, body: body), identifier: 0)
        let button = ViewRecordNode(record: ViewRecord(view: Button.self, body: body), identifier: 1)
        let toggle = ViewRecordNode(record: ViewRecord(view: Toggle.self, body: body), identifier: 2)
        let removed = ViewRecordNode(record: ViewRecord(view: Button.self, body: body), identifier: 3)
        let hiddenToggle = ViewRecordNode(record: ViewRecord(view: Toggle.self, body: body), identifier: 4)
        root.children = [button, removed]
        button.children = [toggle]
        removed.children = [hiddenToggle]
        removed.isRemoved = true

        #expect(root.find(matching: Toggle.self, identifier: 2) === toggle)
        #expect(root.find(matching: Button.self, identifier: 1) === button)
        #expect(root.find(matching: Button.self, identifier: 3) == nil)
        #expect(root.find(matching: Toggle.self, identifier: 4) == nil)
    }
}
