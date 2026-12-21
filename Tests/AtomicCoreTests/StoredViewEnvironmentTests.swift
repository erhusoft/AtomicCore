import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private struct ProbeKey: EnvironmentKey {
    static var defaultValue: Int { 0 }
}

private extension EnvironmentValues {
    var probe: Int {
        get { self[ProbeKey.self] }
        set { self[ProbeKey.self] = newValue }
    }
}

private final class Seen {
    var values: [Int] = []
}

private struct Reader: View {
    @Environment(\.probe) private var value
    let seen: Seen

    var body: some View {
        seen.values.append(value)
        return Text("\(value)")
    }
}

/// Puts a view it was given under an environment of its own.
private struct Holder<Content: View>: View {
    let content: Content

    var body: some View {
        VStack { content }.environment(\.probe, 7)
    }
}

@Suite @MainActor
 struct StoredViewEnvironmentTests {
    @Test func aViewKeptAsAPropertyReadsTheEnvironmentWhereItIsPlaced() {
        let seen = Seen()
        let view = Holder(content: Reader(seen: seen))
        let host = GraphHost(sharedGraph: Graph())
        var outputs: ViewOutputs?
        host.onInstantiateOutputs = { h in
            outputs = h.makeRootView(view) { value, inputs in Holder<Reader>._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        host.render(at: Time(seconds: 0)) { _ in _ = outputs?[DisplayListOutputKey.self]?.value }
        #expect(seen.values == [7])
    }
}

private final class Probe {
    var toggle: (() -> Void)?
    var increment: (() -> Void)?
}

private struct Counter: View {
    @State private var count = 0
    @Environment(\.probe) private var value
    let seen: Seen
    let probe: Probe

    var body: some View {
        probe.increment = { count += 1 }
        seen.values.append(count)
        return Text("\(count) \(value)")
    }
}

/// Shows the same view value, takes it away and shows it again.
private struct Toggled: View {
    @State private var shown = true
    let content: Counter

    var body: some View {
        content.probe.toggle = { shown.toggle() }
        return VStack {
            if shown { content }
        }
    }
}

@Suite @MainActor
 struct ReusedViewValueTests {
    @Test func aViewValuePutBackStartsAfresh() {
        let seen = Seen()
        let probe = Probe()
        let view = Toggled(content: Counter(seen: seen, probe: probe))
        let host = GraphHost(sharedGraph: Graph())
        var outputs: ViewOutputs?
        host.onInstantiateOutputs = { h in
            outputs = h.makeRootView(view) { value, inputs in Toggled._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        func render() {
            host.render(at: Time(seconds: 0)) { _ in _ = outputs?[DisplayListOutputKey.self]?.value }
        }
        render()
        probe.increment?()
        render()
        probe.toggle?()
        render()
        probe.toggle?()
        render()
        #expect(seen.values == [0, 1, 0])
    }
}
