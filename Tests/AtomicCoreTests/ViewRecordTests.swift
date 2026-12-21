import Testing
@_spi(Host) import AtomicCore
import AtomicGraph

@Suite("ViewRecordTests")
@MainActor
struct ViewRecordTests {
    private struct Button: Equatable, ViewRecordable {
        static var recordedPropertyNames: [String] { ["title"] }; var title: String }
    private struct Toggle: Equatable, ViewRecordable {
        static var recordedPropertyNames: [String] { ["isOn"] }; var isOn: Bool }

    /// C12 step 1 (DISENO-C12-REGISTRO-TIPO-VISTA §5): a record keeps the view type and the attribute of its body, and a
    /// type predicate matches only the record's own type.
    @Test
    func recordKeepsTypeAndBodyAndMatchesOnlyItsOwnType() {
        let graph = Graph()
        let body = graph.rootSubgraph.apply { Attribute(value: Button(title: "OK")) }
        let record = ViewRecord(type: Button.self, body: body.erased)

        #expect(ObjectIdentifier(record.type) == ObjectIdentifier(Button.self))
        #expect(record.body == body.erased)
        #expect(record.matches(Button.self))
        #expect(!record.matches(Toggle.self))
    }

    /// C12 step 2 (§5 test 2): the stored properties of the view are enumerated in declaration order, and computed
    /// properties are not included.
    @Test
    func metaPropertiesListsStoredPropertiesInDeclarationOrderWithoutComputedOnes() {
        struct Form: Equatable, ViewRecordable {
        static var recordedPropertyNames: [String] { ["title", "isOn"] };
            var title: String
            var isOn: Bool
            var summary: String { title }
        }
        let graph = Graph()
        let body = graph.rootSubgraph.apply { Attribute(value: 0) }
        let record = ViewRecord(view: Form.self, body: body.erased)

        #expect(record.metaPropertyNames == ["title", "isOn"])
    }
}
