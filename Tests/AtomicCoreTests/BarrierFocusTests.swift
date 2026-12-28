import AtomicGraph
import Testing
@_spi(Host) @testable import AtomicCore

/// Verifies that showing a modal `.barrier` (such as an `.alert`) over a focused input does not clear its focus state,
/// matching SwiftUI macOS 15.8.3 [O: AtomicUI/Probes, `restaurant-forms`, native/restaurant-forms.txt:12].
@MainActor @Suite("BarrierFocusTests") struct BarrierFocusTests {
    private struct CoveredInput: View {
        let isFocused: () -> Bool
        let setFocused: (Bool) -> Void
        let showBarrier: Bool

        var body: some View {
            ZStack {
                Text("Buscar")
                    ._onTextInput(focus: { _ in }, input: { _ in })
                    ._focusRequest(get: isFocused, set: setFocused)
                if showBarrier {
                    Color.clear._barrier {}
                }
            }
        }
    }

    @Test func modalBarrierDoesNotClearUnderlyingFocusState() {
        var focused = true
        var focusEvents: [Bool] = []
        var showBarrier = false
        var input: Attribute<CoveredInput>?

        func makeView() -> CoveredInput {
            CoveredInput(
                isFocused: { focused },
                setFocused: { newValue in
                    focused = newValue
                    focusEvents.append(newValue)
                },
                showBarrier: showBarrier
            )
        }

        let host = GraphHost()
        host.onInstantiateOutputs = { h in
            h.makeRootView(makeView()) { value, inputs in
                input = value.value
                return CoveredInput._makeView(view: value, inputs: inputs)
            }
        }
        host.instantiateIfNeeded()
        host.setViewportSize(LayoutSize(width: 200, height: 100))
        host.render(at: Time(seconds: 0)) { _ in }
        _ = host.reconcileFocus()
        #expect(host.hasKeyboardFocus)
        #expect(focused == true)
        focusEvents.removeAll()

        // Presenting a modal barrier over the focused field must keep its focus state intact.
        showBarrier = true
        input?.value = makeView()
        host.render(at: Time(seconds: 1)) { _ in }
        _ = host.reconcileFocus()
        #expect(focused == true)
        #expect(focusEvents.isEmpty)

        // Dismissing the barrier leaves the field focused without spurious transitions.
        showBarrier = false
        input?.value = makeView()
        host.render(at: Time(seconds: 2)) { _ in }
        _ = host.reconcileFocus()
        #expect(host.hasKeyboardFocus)
        #expect(focused == true)
        #expect(focusEvents.isEmpty)
    }
}
