import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

/// Alternating rows and columns, `depth` levels deep.
private func nest(_ depth: Int) -> AnyView {
    var view = AnyView(Text("leaf"))
    for level in 0..<depth {
        let inner = view
        view = level.isMultiple(of: 2)
            ? AnyView(HStack { Text("x"); inner })
            : AnyView(VStack { Text("y"); inner })
    }
    return view
}

@Suite(.serialized) @MainActor
 struct DeepLayoutTests {
    /// Each level may measure its children several times, so the cost has to stay far from doubling per level.
    @Test(.timeLimit(.minutes(1))) func nestedStacksStayAffordable() {
        for depth in [6, 14, 40] {
            let host = GraphHost(sharedGraph: Graph())
            var outputs: ViewOutputs?
            host.onInstantiateOutputs = { h in
                outputs = h.makeRootView(nest(depth)) { AnyView._makeView(view: $0, inputs: $1) }
            }
            host.instantiateIfNeeded()
            host.render(at: Time(seconds: 0)) { _ in }
            let count = withExtendedLifetime(host) { outputs?[DisplayListOutputKey.self]?.value.items.count }
            #expect(count == depth + 1)
        }
    }
}
