import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class CloseLog: @unchecked Sendable {
    var events: [String] = []
    var text: String { events.joined(separator: " ") }
}

private final class CloseProbe {
    var step: (() -> Void)?
}

private struct Stepping<Content: View>: View {
    @State var value = 0
    let probe: CloseProbe
    let content: (Int) -> Content

    var body: some View {
        probe.step = { value += 1 }
        return content(value)
    }
}

private final class CloseHarness {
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

/// Verifies `onDisappear` order on window close after dynamic branch, `.id`, `AnyView`, and `ForEach` updates
/// [O: AtomicUI/Probes, `closing`, `transitions`, `lifecycle`].
@Suite(.serialized) @MainActor struct ClosingDisappearOrderTests {
    private let red = Color.red

    private func closeOrder<V: View>(
        changes: Int,
        @ViewBuilder _ content: @escaping (CloseLog, Int) -> V
    ) -> String {
        let log = CloseLog()
        let probe = CloseProbe()
        let harness = CloseHarness(Stepping(probe: probe) { content(log, $0) })
        for _ in 0..<changes {
            probe.step?()
            harness.render()
        }
        log.events.removeAll()
        harness.host.endLifecycle()
        return log.text
    }

    @Test func twoIfAfterOneChangeMatchesSwiftUI() {
        let out = closeOrder(changes: 1) { log, v in
            VStack {
                if true { red.onDisappear { log.events.append("-a") } }
                red.onDisappear { log.events.append("-b") }
                if v.isMultiple(of: 2) { red.onDisappear { log.events.append("-c") } }
                red.onDisappear { log.events.append("-d") }
            }
        }
        #expect(out == "-b -a -d")
    }

    @Test func idBetweenAndIdFirstAfterOneChangeMatchSwiftUI() {
        let between = closeOrder(changes: 1) { log, v in
            VStack {
                red.onDisappear { log.events.append("-a") }
                red.onDisappear { log.events.append("-b") }.id(v)
                red.onDisappear { log.events.append("-c") }
            }
        }
        #expect(between == "-b -a -c")

        let first = closeOrder(changes: 1) { log, v in
            VStack {
                red.onDisappear { log.events.append("-a") }.id(v)
                red.onDisappear { log.events.append("-b") }
                red.onDisappear { log.events.append("-c") }
            }
        }
        #expect(first == "-a -c -b")
    }

    @Test func twoIdsAfterOneAndTwoChangesMatchSwiftUI() {
        @ViewBuilder func make(_ log: CloseLog, _ v: Int) -> some View {
            VStack {
                red.onDisappear { log.events.append("-a") }.id(v)
                red.onDisappear { log.events.append("-b") }
                red.onDisappear { log.events.append("-c") }.id(v)
                red.onDisappear { log.events.append("-d") }
            }
        }
        #expect(closeOrder(changes: 1, make) == "-a -b -c -d")
        #expect(closeOrder(changes: 2, make) == "-c -b -a -d")
    }

    @Test func movingForEachRowsMatchSwiftUI() {
        @ViewBuilder func three(_ log: CloseLog, _ v: Int) -> some View {
            VStack {
                ForEach(v..<(v + 3), id: \.self) { i in
                    red.onDisappear { log.events.append("-\(i)") }
                }
            }
        }
        #expect(closeOrder(changes: 1, three) == "-1 -3 -2")
        #expect(closeOrder(changes: 2, three) == "-4 -3 -2")

        let two = closeOrder(changes: 2) { log, v in
            VStack {
                ForEach([v, v + 1], id: \.self) { i in
                    red.onDisappear { log.events.append("-\(i)") }
                }
            }
        }
        #expect(two == "-2 -3")
    }

    @Test func anyViewAmongOthersMatchesSwiftUI() {
        let out = closeOrder(changes: 1) { log, v in
            VStack {
                red.onDisappear { log.events.append("-q") }
                if v == 0 {
                    AnyView(red.onDisappear { log.events.append("-red") })
                } else {
                    AnyView(Color.blue.onDisappear { log.events.append("-blue") })
                }
                red.onDisappear { log.events.append("-r") }
            }
        }
        #expect(out == "-blue -q -r")
    }
}
