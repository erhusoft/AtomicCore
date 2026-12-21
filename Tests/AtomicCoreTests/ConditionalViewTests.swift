import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Probe {
    var setFlag: ((Bool) -> Void)?
    var setLabel: ((String) -> Void)?
}

private struct Branches: View {
    @State var flag = true
    @State var label = "a"
    let probe: Probe
    var body: some View {
        probe.setFlag = { flag = $0 }
        probe.setLabel = { label = $0 }
        return content
    }

    @ViewBuilder private var content: some View {
        if flag { Text("first \(label)") } else { Text("second \(label)") }
    }
}

private struct MaybeText: View {
    @State var flag: Bool
    let probe: Probe
    var body: some View {
        probe.setFlag = { flag = $0 }
        return content
    }

    @ViewBuilder private var content: some View {
        if flag { Text("optional") }
    }
}

/// Mounts a root view and renders on demand, returning the strings currently drawn.
private final class Mounted {
    let graph = Graph()
    let host: GraphHost
    private var outputs: ViewOutputs?
    private var frame = 0.0

    init<V: View>(_ view: V) {
        host = GraphHost(sharedGraph: graph)
        host.onInstantiateOutputs = { [unowned self] h in
            outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        render()
    }

    func render() {
        host.render(at: Time(seconds: frame)) { _ in }
        frame += 0.1
    }

    var strings: [String] {
        render()
        let items = outputs?[DisplayListOutputKey.self]?.value.items ?? []
        return items.map { item in
            if case let .text(string, _, _, _, _, _, _, _, _) = item.content { return string }
            return "?"
        }
    }
}

@Suite(.serialized) @MainActor
 struct ConditionalViewTests {
    @Test func ifElseShowsTheCurrentBranch() {
        let probe = Probe()
        let view = Mounted(Branches(probe: probe))
        #expect(view.strings == ["first a"])
        probe.setFlag?(false)
        #expect(view.strings == ["second a"])
        probe.setFlag?(true)
        #expect(view.strings == ["first a"])
    }

    @Test func switchingBranchesReleasesThePreviousSubgraph() {
        let probe = Probe()
        let view = Mounted(Branches(probe: probe))
        #expect(view.strings == ["first a"])
        let subgraphs = view.graph.liveSubgraphCount
        for flag in [false, true, false, true, false] {
            probe.setFlag?(flag)
            #expect(view.strings.count == 1)
        }
        #expect(view.graph.liveSubgraphCount == subgraphs)
    }

    @Test func optionalContentAppearsAndDisappears() {
        let probe = Probe()
        let view = Mounted(MaybeText(flag: false, probe: probe))
        #expect(view.strings == [])
        probe.setFlag?(true)
        #expect(view.strings == ["optional"])
        probe.setFlag?(false)
        #expect(view.strings == [])
        probe.setFlag?(true)
        #expect(view.strings == ["optional"])
    }
}
