import Testing
@testable import AtomicCore

@MainActor @Suite struct StateInitialValueTests {
    @Test func anInitialValueIsTheWrappedValue() {
        let state = State(initialValue: 7)
        #expect(state.wrappedValue == 7)
    }
}
