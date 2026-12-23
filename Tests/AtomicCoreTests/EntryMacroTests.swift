import Testing
@_spi(Host) @testable import AtomicCore

private struct Mark: Equatable { var name = "none" }

extension EnvironmentValues {
    @Entry fileprivate var plain: Int = 3
    @Entry fileprivate var inferred = ["a": [1, 2]]
    @Entry fileprivate var maybe: String?
    @Entry fileprivate var text = "a = \"b\": // c" // A comment: = 1
    @Entry fileprivate var work: (Int) -> Int = { value in value + 1 }
    @Entry fileprivate var mark: Mark = Mark(name: "own")
    @Entry fileprivate var `default`: Bool = true
}

extension Transaction { @Entry fileprivate var reason: String = "nothing" }
extension ContainerValues { @Entry fileprivate var badge: Int? = 7 }

@Suite struct EntryMacroTests {
    @Test func entriesHaveTheirDefaultsAndKeepWhatIsGiven() {
        var values = EnvironmentValues()
        #expect(values.plain == 3 && values.inferred == ["a": [1, 2]] && values.maybe == nil)
        #expect(values.text == "a = \"b\": // c" && values.work(1) == 2 && values.mark.name == "own" && values.default)
        values.plain = 4
        values.maybe = "x"
        values.work = { $0 * 10 }
        #expect(values.plain == 4 && values.maybe == "x" && values.work(2) == 20)
        var transaction = Transaction()
        #expect(transaction.reason == "nothing")
        transaction.reason = "asked"
        #expect(transaction.reason == "asked")
        var container = ContainerValues()
        #expect(container.badge == 7)
        container.badge = nil
        #expect(container.badge == nil)
    }
}
