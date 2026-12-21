import Testing
import Foundation
@_spi(Host) import AtomicCore
import AtomicGraph

/// C12 measurement: the cost of building a `ViewRecord` from a `ViewRecordable` type, in release.
/// Run with: swift test -c release -Xswiftc -enable-testing --filter ViewRecordPerformance
@Suite("ViewRecordPerformance")
@MainActor
struct ViewRecordPerformanceTests {
    private struct Button: Equatable, ViewRecordable {
        static var recordedPropertyNames: [String] { ["title", "isEnabled", "tint"] }; var title: String; var isEnabled: Bool; var tint: Int }
    private struct Toggle: Equatable, ViewRecordable {
        static var recordedPropertyNames: [String] { ["isOn", "label"] }; var isOn: Bool; var label: String }

    @Test
    func measureRecordCreationFromViewValues() {
        let graph = Graph()
        let body = graph.rootSubgraph.apply { Attribute(value: 0) }.erased
        let count = 100_000
        var checksum = 0

        let start = ContinuousClock.now
        for i in 0..<count {
            let record = ViewRecord(view: Button.self, body: body)
            checksum &+= record.metaPropertyNames.count
        }
        let buttonTime = start.duration(to: ContinuousClock.now)

        let start2 = ContinuousClock.now
        for i in 0..<count {
            let record = ViewRecord(view: Toggle.self, body: body)
            checksum &+= record.metaPropertyNames.count
        }
        let toggleTime = start2.duration(to: ContinuousClock.now)

        print("PERF ViewRecord from Button (3 stored), 100k: \(buttonTime) checksum \(checksum)")
        print("PERF ViewRecord from Toggle (2 stored), 100k: \(toggleTime) checksum \(checksum)")
    }
}
