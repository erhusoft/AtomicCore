import Testing
import Foundation
@testable import AtomicCore

@Suite("AttributedText, AXChartDescriptor, and WorldRecenterPhase Tests")
struct AttributedTextAndCoreEnumsTests {

    // 1. AttributedText protocols & enum
    struct MyFormattingDefinition: AttributedTextFormattingDefinition {
        var name: String { "bold" }
    }

    struct MyConstraint: AttributedTextValueConstraint {
        func validate(_ value: Any) -> Bool { true }
    }

    @Test("AttributedTextFormatting and definition protocols")
    func attributedTextFormattingBasics() {
        let definition = MyFormattingDefinition()
        #expect(definition.name == "bold")

        let constraint = MyConstraint()
        #expect(constraint.validate("test"))

        let format = AttributedTextFormatting.plain
        #expect(format == .plain)
    }

    // 2. AXChartDescriptorRepresentable
    struct MockChartDescriptor: Sendable {}

    struct MyChart: AXChartDescriptorRepresentable {
        func makeChartDescriptor() -> MockChartDescriptor {
            MockChartDescriptor()
        }
    }

    @Test("AXChartDescriptorRepresentable protocol")
    func chartDescriptorBasics() {
        let chart = MyChart()
        let descriptor = chart.makeChartDescriptor()
        #expect(type(of: descriptor) == MockChartDescriptor.self)
    }

    // 3. Enums: WorldRecenterPhase & _DeviceVariant
    @Test("WorldRecenterPhase & _DeviceVariant enums")
    func enumsBasics() {
        let recentered = WorldRecenterPhase.recentered
        let failed = WorldRecenterPhase.failed
        #expect(recentered != failed)

        let phone = _DeviceVariant.phone
        let pad = _DeviceVariant.pad
        #expect(phone != pad)
    }
}
