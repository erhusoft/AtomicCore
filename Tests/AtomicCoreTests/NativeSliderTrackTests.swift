import Testing
import AtomicRender
import AtomicGraph
@_spi(Host) @testable import AtomicCore

/// A slider track can draw the platform's own slider, which still follows the pointer.
@Suite(.serialized)
@MainActor
struct NativeSliderTrackTests {
    private func items<V: View>(_ view: V) throws -> [DisplayListItem] {
        let host = GraphHost(sharedGraph: Graph())
        var outputs: ViewOutputs?
        host.onInstantiateOutputs = { h in
            outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        return try #require(host.render(at: Time(seconds: 0)) { _ in outputs?[DisplayListOutputKey.self]?.value }).items
    }

    @Test func aNativeTrackDrawsTheControlAtItsValue() throws {
        let track = _SliderTrack(fraction: 0.25, native: RenderControl(.slider, tickMarks: 5), height: 20, thumb: 20) { _ in }
        let drawn = try items(track.frame(width: 180).tint(Color(red: 1, green: 0, blue: 0)))
        let controls = drawn.compactMap { item -> (RenderControl, LayoutSize)? in
            if case let .control(control)? = item.content { return (control, item.size) }
            return nil
        }
        try #require(controls.count == 1)
        let (control, size) = controls[0]
        #expect(control.kind == .slider && control.value == 0.25 && control.tickMarks == 5)
        #expect(control.tint == RenderColor(red: 1, green: 0, blue: 0))
        #expect(size == LayoutSize(width: 180, height: 20))
        // It can still be dragged, and draws nothing else.
        #expect(drawn.contains { if case .hitRegion? = $0.content { true } else { false } })
        #expect(!drawn.contains { if case .ellipse? = $0.content { true } else { false } })
    }
}
