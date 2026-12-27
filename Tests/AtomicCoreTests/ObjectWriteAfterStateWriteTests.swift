#if canImport(Combine)
import Combine
import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Log { var events: [String] = [] }
private final class Shown: ObservableObject { @Published var shown = true }
private final class Acts { var hide: () -> Void = {} }

/// Hides itself with an animation and, in another transaction, is taken away, as the Restaurant app's toast is.
private struct ToastLike: View {
    @ObservedObject var model: Shown
    @State var isVisible = true
    let log: Log
    let acts: Acts

    var body: some View {
        log.events.append("body \(model.shown) \(isVisible)")
        acts.hide = { withAnimation { isVisible = false }; model.shown = false }
        return Group {
            if model.shown {
                Color.red
                    .onChange(of: isVisible) { log.events.append("visible \($1)") }
                    .onDisappear { log.events.append("-toast") }
            }
        }
    }
}

private final class Mounted {
    let host = GraphHost(sharedGraph: Graph())
    private var outputs: ViewOutputs?
    private var frame = 0.0
    init<V: View>(_ view: V) {
        host.onInstantiateOutputs = { [unowned self] h in
            outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        render()
    }
    func render() {
        for _ in 0..<8 {
            frame += 0.1
            host.render(at: Time(seconds: frame)) { _ in }
            guard host.processLifecycle() else { return }
        }
    }
}

@Suite(.serialized) @MainActor struct ObjectWriteAfterStateWriteTests {
    /// The object is read as it was before it changes, so the state written before, in another transaction, is seen
    /// with it: the view that is taken away hears its last change.
    @Test func whatWasWrittenBeforeAnObjectChangesInAnotherTransactionIsSeenWithTheObjectAsItWas() {
        let log = Log(), acts = Acts()
        let view = Mounted(ToastLike(model: Shown(), log: log, acts: acts))
        log.events = []
        acts.hide()
        view.render()
        #expect(log.events == ["body true false", "visible false", "body false false", "-toast"])
    }
}
#endif
