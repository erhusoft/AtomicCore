import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

/// A text with no color of its own is drawn in the primary color of its color scheme.
@Suite(.serialized)
@MainActor
struct SchemeTextColorTests {
    private func color<V: View>(_ view: V) throws -> (Double, Double, Double, Double) {
        let host = GraphHost(sharedGraph: Graph())
        var outputs: ViewOutputs?
        host.onInstantiateOutputs = { h in
            outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        let list = try #require(host.render(at: Time(seconds: 0)) { _ in outputs?[DisplayListOutputKey.self]?.value })
        for item in list.items {
            if case let .text(_, _, _, _, _, r, g, b, a)? = item.content { return (r, g, b, a) }
        }
        return try #require(nil as (Double, Double, Double, Double)?)
    }

    @Test func aTextFollowsTheSchemeAroundIt() throws {
        let light = try color(Text("hola"))
        #expect(light.0 == 0 && light.1 == 0 && light.2 == 0)
        let dark = try color(Text("hola").environment(\.colorScheme, .dark))
        #expect(dark.0 == 1 && dark.1 == 1 && dark.2 == 1 && dark.3 > 0.8)
        // A color of its own wins.
        let red = try color(Text("hola").foregroundColor(Color(red: 1, green: 0, blue: 0)).environment(\.colorScheme, .dark))
        #expect(red.0 == 1 && red.1 == 0)
    }
}
