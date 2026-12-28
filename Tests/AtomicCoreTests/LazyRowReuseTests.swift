import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

/// Verifies that a lazy `ForEach` row removed by filtering/data changes is retained in a bounded LRU cache so that
/// returning with unchanged inputs reuses its subgraph without re-evaluating `body`, while still firing `onAppear`,
/// matching SwiftUI macOS 15.8.3 [O: AtomicUI/Probes, `restaurant-lists`, native/restaurant-lists.txt:4,6].
@Suite(.serialized) @MainActor
struct LazyRowReuseTests {
    private final class Log {
        var bodies: [String] = []
        var events: [String] = []
        var filter: ((Bool) -> Void)?
    }

    private struct Row: View {
        let name: String
        let log: Log
        @State private var marker = 0

        var body: some View {
            log.bodies.append("\(name)-\(marker)")
            return Text(name)
                .frame(height: 20)
                .onAppear { log.events.append("+\(name)") }
                .onDisappear { log.events.append("-\(name)") }
        }
    }

    private struct FilteredLazyList: View {
        let log: Log
        @State private var filtered = false
        private let all = ["Agua", "Café", "Té", "Jugo"]

        private var visible: [String] {
            filtered ? ["Café", "Té"] : all
        }

        var body: some View {
            LazyVStack(spacing: 0) {
                ForEach(visible, id: \.self) { item in
                    Row(name: item, log: log)
                }
            }
            .modifier(_ScrollModifier(
                axes: .vertical,
                showsIndicators: false,
                offset: .zero,
                onScroll: { _ in }
            ))
            .frame(width: 200, height: 120)
            .onAppear {
                log.filter = { filtered = $0 }
            }
        }
    }

    @Test func filteredOutLazyRowsReuseSubgraphWithoutReevaluatingBodyWhenUnfiltered() throws {
        let log = Log()
        let host = GraphHost(sharedGraph: Graph())
        var outputs: ViewOutputs?
        host.onInstantiateOutputs = { h in
            outputs = h.makeRootView(FilteredLazyList(log: log)) { value, inputs in
                FilteredLazyList._makeView(view: value, inputs: inputs)
            }
        }
        host.setViewportSize(LayoutSize(width: 200, height: 120))
        host.instantiateIfNeeded()

        func settle(_ baseTime: Double) {
            for step in 0..<4 {
                host.render(at: Time(seconds: baseTime + Double(step) * 0.01)) { _ in }
                host.processLifecycle()
            }
            _ = outputs?[DisplayListOutputKey.self]?.value
        }

        settle(0)
        #expect(log.bodies.sorted() == ["Agua-0", "Café-0", "Jugo-0", "Té-0"])
        #expect(log.events.sorted() == ["+Agua", "+Café", "+Jugo", "+Té"])

        let setFiltered = try #require(log.filter)
        log.bodies.removeAll()
        log.events.removeAll()
        setFiltered(true)
        settle(1)
        #expect(log.events.sorted() == ["-Agua", "-Jugo"])

        log.bodies.removeAll()
        log.events.removeAll()
        setFiltered(false)
        settle(2)
        // Returning rows with unchanged inputs reuse their cached subgraphs: body does not re-run, onAppear does.
        #expect(log.bodies.isEmpty)
        #expect(log.events.sorted() == ["+Agua", "+Jugo"])
    }
}
