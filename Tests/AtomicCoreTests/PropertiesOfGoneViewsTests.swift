import AtomicGraph
import Testing
@_spi(Host) @testable import AtomicCore

private struct NumberKey: EnvironmentKey { static let defaultValue = 0 }
private extension EnvironmentValues {
    var number: Int {
        get { self[NumberKey.self] }
        set { self[NumberKey.self] = newValue }
    }
}

private final class Counter: ObservableObject { @Published var total = 5 }

/// An action may run after the view that made it is gone: one that waits for a sheet to close, for example. It finds
/// what the view had last, as in SwiftUI.
@MainActor @Suite(.serialized) struct PropertiesOfGoneViewsTests {
    private final class Late {
        var hide: (() -> Void)?
        var number: (() -> Int)?
        var whole: (() -> Int)?
        var object: (() -> Int)?
    }

    private struct Child: View {
        @Environment(\.number) var number
        @Environment(\.self) var whole
        @EnvironmentObject var counter: Counter
        let late: Late

        var body: some View {
            late.number = { number }
            late.whole = { whole.number }
            late.object = { counter.total }
            return Color.clear
        }
    }

    private struct Parent: View {
        @State var isShown = true
        let late: Late
        let counter = Counter()

        var body: some View {
            late.hide = { isShown = false }
            return Group {
                if isShown { Child(late: late).environment(\.number, 4).environmentObject(counter) }
            }
        }
    }

    @Test func theEnvironmentStaysWithTheActionsOfAViewThatIsGone() throws {
        let late = Late()
        let host = GraphHost(sharedGraph: Graph())
        host.onInstantiateOutputs = { host in
            _ = host.makeRootView(Parent(late: late)) { value, inputs in Parent._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        host.render(at: Time(seconds: 0)) { _ in }
        #expect(late.number?() == 4 && late.whole?() == 4 && late.object?() == 5)
        let hide = try #require(late.hide)
        hide()
        host.render(at: Time(seconds: 0)) { _ in }
        #expect(late.number?() == 4 && late.whole?() == 4 && late.object?() == 5)
    }
}
