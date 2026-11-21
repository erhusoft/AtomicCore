import Testing
@_spi(Host) import SAGCore
import SwiftAttributeGraph

@Suite("ViewRecordTests")
struct ViewRecordTests {
    private struct Button: Equatable { var title: String }
    private struct Toggle: Equatable { var isOn: Bool }

    /// C12 step 1 (DISENO-C12-REGISTRO-TIPO-VISTA §5): a record keeps the view type and the attribute of its body, and a
    /// type predicate matches only the record's own type.
    @Test
    func recordKeepsTypeAndBodyAndMatchesOnlyItsOwnType() {
        let graph = Graph()
        let body = graph.makeInput(Button(title: "OK"))
        let record = ViewRecord(type: Button.self, body: body.erased)

        #expect(ObjectIdentifier(record.type) == ObjectIdentifier(Button.self))
        #expect(record.body == body.erased)
        #expect(record.matches(Button.self))
        #expect(!record.matches(Toggle.self))
    }
}
