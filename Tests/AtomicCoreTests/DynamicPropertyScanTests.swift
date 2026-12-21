import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

/// Two objects that point at each other, as the internals of a publisher do.
private final class Node {
    var next: Node?
}

private struct HoldsACycle: View {
    let node: Node
    @State private var count = 3

    var body: some View { Text("count \(count)") }
}

@Suite(.serialized) @MainActor
 struct DynamicPropertyScanTests {
    @Test(.timeLimit(.minutes(1))) func aViewThatHoldsObjectsWithACycleMounts() {
        let first = Node()
        let second = Node()
        first.next = second
        second.next = first
        let host = GraphHost(sharedGraph: Graph())
        var outputs: ViewOutputs?
        let view = HoldsACycle(node: first)
        host.onInstantiateOutputs = { h in
            outputs = h.makeRootView(view) { value, inputs in HoldsACycle._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        host.render(at: Time(seconds: 0)) { _ in }
        let items = withExtendedLifetime(host) { outputs?[DisplayListOutputKey.self]?.value.items ?? [] }
        let texts = items.compactMap { item -> String? in
            if case let .text(string, _, _, _, _, _, _, _, _) = item.content { return string } else { return nil }
        }
        #expect(texts == ["count 3"])
        first.next = nil
    }
}
