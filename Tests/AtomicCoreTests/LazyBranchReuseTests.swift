import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

@Suite(.serialized) @MainActor
struct LazyBranchReuseTests {
    private final class Trace {
        var events: [String] = []
        var advance: (() -> Void)?
    }

    private struct Living: View {
        let name: String
        let value: Int
        let trace: Trace
        @State private var born: Int

        init(_ name: String, value: Int, trace: Trace) {
            self.name = name
            self.value = value
            self.trace = trace
            _born = State(initialValue: value)
        }

        var body: some View {
            Color.red.frame(width: 4, height: 4)
                .onAppear { trace.events.append("+\(name)") }
                .onDisappear { trace.events.append("-\(name)") }
                .onChange(of: value) { trace.events.append("\(name)@\(born)") }
        }
    }

    private struct Alternatives: View {
        let trace: Trace
        @State private var value = 0

        var body: some View {
            LazyVStack {
                if value.isMultiple(of: 2) {
                    Living("a", value: value, trace: trace)
                } else {
                    Living("b", value: value, trace: trace)
                }
            }
            .onAppear { trace.advance = { value += 1 } }
        }
    }

    private struct NamedRow: View {
        let trace: Trace
        @State private var value = 0

        var body: some View {
            LazyVStack {
                Color.red.frame(height: 4)
                Living("x", value: value, trace: trace).id(value.isMultiple(of: 2))
                Color.red.frame(height: 4)
            }
            .onAppear { trace.advance = { value += 1 } }
        }
    }

    private func mount<V: View>(_ view: V) -> GraphHost {
        let host = GraphHost(sharedGraph: Graph())
        host.onInstantiateOutputs = { host in
            host.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
        }
        host.setViewportSize(LayoutSize(width: 100, height: 100))
        host.instantiateIfNeeded()
        return host
    }

    private func render(_ host: GraphHost, at time: Double) {
        for frame in 0..<4 {
            host.render(at: Time(seconds: time + Double(frame) * 0.01)) { _ in }
            guard host.processLifecycle() else { break }
        }
    }

    @Test func explicitlyIdentifiedLazyRowsKeepStateOnReturn() throws {
        let trace = Trace()
        let host = mount(NamedRow(trace: trace))
        render(host, at: 0)
        let advance = try #require(trace.advance)
        advance()
        render(host, at: 1)

        // Case 177 of native/random-identity.txt reuses the first row when its ID returns.
        trace.events.removeAll()
        advance()
        render(host, at: 2)
        #expect(trace.events.filter { $0.contains("@") } == ["x@0"])

        trace.events.removeAll()
        advance()
        render(host, at: 3)
        #expect(trace.events.filter { $0.contains("@") } == ["x@1"])
    }

    @Test func returningAlternativesKeepStateAndObserveTheNewValue() throws {
        let trace = Trace()
        let host = mount(Alternatives(trace: trace))
        render(host, at: 0)
        let advance = try #require(trace.advance)
        #expect(trace.events == ["+a"])
        trace.events.removeAll()
        advance()
        render(host, at: 1)
        #expect(trace.events == ["+b", "-a"])

        // Case 94 of native/random-identity.txt also changes sibling views. Check the returning
        // branch's lifetime and retained value separately from the siblings' callback order.
        trace.events.removeAll()
        advance()
        render(host, at: 2)
        #expect(trace.events.filter { !$0.contains("@") } == ["+a", "-b"])
        #expect(trace.events.filter { $0.contains("@") } == ["a@0"])

        trace.events.removeAll()
        advance()
        render(host, at: 3)
        #expect(trace.events.filter { !$0.contains("@") } == ["+b", "-a"])
        #expect(trace.events.filter { $0.contains("@") } == ["b@1"])
    }
}
