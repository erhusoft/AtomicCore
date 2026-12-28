import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Log {
    var values: [Int] = []
}

private struct Counter: View {
    @State var count = 0
    let log: Log

    var body: some View {
        Text("count \(count)").onTapGesture {
            count += 1
            count += 1
            log.values.append(count)
            let binding = $count
            binding.wrappedValue += 1
            log.values.append(binding.wrappedValue)
        }
    }
}

private struct Toggling: View {
    @State var on = false
    let log: Log

    var body: some View {
        Text(on ? "on" : "off").onTapGesture {
            // Back to where it was before anything is drawn.
            on = true
            on = false
            log.values.append(on ? 1 : 0)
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
        _ = texts
    }

    var texts: [String] {
        frame += 0.1
        host.render(at: Time(seconds: frame)) { _ in }
        return (outputs?[DisplayListOutputKey.self]?.value.items ?? []).compactMap {
            if case let .text(string, _, _, _, _, _, _, _, _) = $0.content { return string } else { return nil }
        }
    }

    func tap() {
        host.send(.down(LayoutPoint(x: 2, y: 2), time: 0))
        host.send(.up(LayoutPoint(x: 2, y: 2), time: 0.1))
    }
}

@Suite(.serialized) @MainActor
 struct StateReadBackTests {
    @Test func aWriteIsReadBackAtOnce() {
        let log = Log()
        let view = Mounted(Counter(log: log))
        view.tap()
        #expect(log.values == [2, 3])
        #expect(view.texts == ["count 3"])
        view.tap()
        #expect(log.values == [2, 3, 5, 6])
        #expect(view.texts == ["count 6"])
    }

    @Test func undoingAWriteBeforeDrawingLeavesTheViewRight() {
        let log = Log()
        let view = Mounted(Toggling(log: log))
        view.tap()
        #expect(log.values == [0])
        #expect(view.texts == ["off"])
    }

    @Test func writingStateDuringBodyEvaluationIsIgnored() {
        struct MutatesInBody: View {
            @State var active: Int? = nil
            let log: Log

            var body: some View {
                if active == nil {
                    active = 1
                }
                return Text("active \(active.map(String.init) ?? "nil")")
                    .onAppear {
                        log.values.append(active ?? -1)
                    }
            }
        }
        let log = Log()
        let view = Mounted(MutatesInBody(log: log))
        view.host.processLifecycle()
        // Matches SwiftUI macOS 15.8.3 [O: AtomicUI/Probes, `restaurant-lists`, native/restaurant-lists.txt:7].
        #expect(log.values == [-1])
        #expect(view.texts == ["active nil"])
    }
}
