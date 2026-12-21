import Testing
import Foundation
@testable import AtomicCore

private final class SampleModel: @unchecked Sendable {
    var title: String = "Initial"
    var score: Int = 10
}

private struct TestContainerTag: ContainerValueKey {
    static let defaultValue: String = "default"
}

@Suite("TextSelectabilityAndDataFlowTests")
@MainActor
struct TextSelectabilityAndDataFlowTests {
    @Test
    func testTextSelectability() {
        let disabled = DisabledTextSelectability.disabled
        #expect(!disabled.allowsSelection)

        let enabled = EnabledTextSelectability.enabled
        #expect(enabled.allowsSelection)

        var env = EnvironmentValues()
        #expect(env.textSelectability == nil)

        env.textSelectability = enabled
        #expect(env.textSelectability?.allowsSelection == true)
    }

    @Test
    func testBindableDynamicMemberLookup() {
        let model = SampleModel()
        let bindable = Bindable(model)

        let titleBinding = bindable.title
        #expect(titleBinding.wrappedValue == "Initial")

        titleBinding.wrappedValue = "Updated"
        #expect(model.title == "Updated")

        let scoreBinding = bindable.score
        #expect(scoreBinding.wrappedValue == 10)
        scoreBinding.wrappedValue = 25
        #expect(model.score == 25)
    }

    @Test
    func testContainerValues() {
        var container = ContainerValues()
        #expect(container[TestContainerTag.self] == "default")

        container[TestContainerTag.self] = "customValue"
        #expect(container[TestContainerTag.self] == "customValue")
    }

    @Test
    func testViewModifiersIntegration() {
        let model = SampleModel()
        let view = Text("Selectable")
            .textSelection(.enabled)
            .environmentObject(model)

        let _ = view
    }
}
