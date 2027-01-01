import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

/// A lazy stack in a scroll view whose bar takes room of its own, as the classic scroll bars of the Mac do, is
/// measured at two breadths in each pass: with the bar and without it. What it learned of its rows at one breadth has
/// to outlast a measure at the other, or each pass would learn it again and ask for one more.
@Suite("LazyStackGutterTests")
@MainActor
struct LazyStackGutterTests {
    private struct Sidebar: View {
        var body: some View {
            LazyVStack(alignment: .leading, spacing: 5) {
                Color.blue.frame(height: 20).padding(.bottom, 4)
                ForEach(0..<16, id: \.self) { _ in
                    Color.red.frame(height: 14)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .modifier(_ScrollModifier(axes: .vertical, showsIndicators: true, offset: LayoutPoint(x: 0, y: 0), onScroll: { _ in }))
            .environment(\EnvironmentValues._scrollerGutter, 15)
            .frame(width: 238, height: 348)
        }
    }

    private struct GridSidebar: View {
        var body: some View {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 5) {
                Color.blue.frame(height: 20)
                ForEach(0..<31, id: \.self) { _ in
                    Color.red.frame(height: 14)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .modifier(_ScrollModifier(axes: .vertical, showsIndicators: true, offset: LayoutPoint(x: 0, y: 0), onScroll: { _ in }))
            .environment(\EnvironmentValues._scrollerGutter, 15)
            .frame(width: 238, height: 348)
        }
    }

    @Test func aLazyStackBesideAClassicScrollBarSettles() {
        Self.expectSettles(Sidebar())
    }

    @Test func aLazyGridBesideAClassicScrollBarSettles() {
        Self.expectSettles(GridSidebar())
    }

    private static func expectSettles<Root: View>(_ root: Root) {
        let host = GraphHost(sharedGraph: Graph())
        host.setViewportSize(LayoutSize(width: 238, height: 348))
        host.onInstantiateOutputs = { h in
            _ = h.makeRootView(root) { value, inputs in Root._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        var time = 0.0
        var pending: [Bool] = []
        for _ in 0..<8 {
            host.render(at: Time(seconds: time)) { _ in }
            time += 0.05
            pending.append(host.hasPendingTransactions)
        }
        // The rows made in the first passes may ask for one more; then nothing is left to do.
        #expect(pending.suffix(4) == [false, false, false, false], "pending after each pass: \(pending)")
    }
}
