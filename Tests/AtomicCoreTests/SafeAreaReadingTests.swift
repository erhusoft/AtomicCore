import AtomicGraph
import CoreGraphics
import Testing
@_spi(Host) @testable import AtomicCore

/// What a view hears of the safe area, and what scrolls behind it. The numbers are those of SwiftUI.
@MainActor @Suite struct SafeAreaReadingTests {
    private final class Heard: @unchecked Sendable {
        var insets: [String: EdgeInsets] = [:]
        var geometry: ScrollGeometry?
        var changes: [String] = []
    }

    private func draw(_ view: some View, width: Double, height: Double, safeArea: LayoutInsets = .zero) -> [DisplayListItem] {
        let host = GraphHost()
        host.setSafeArea(safeArea)
        host.setViewportSize(LayoutSize(width: width, height: height))
        var list: WeakAttribute<DisplayList>?
        host.onInstantiateOutputs = { host in
            let outputs = host.makeRootView(view) { value, inputs in
                func make<V: View>(_ value: GraphValue<V>) -> ViewOutputs { V._makeView(view: value, inputs: inputs) }
                return make(value)
            }
            list = outputs[DisplayListOutputKey.self].map { WeakAttribute($0) }
        }
        var items: [DisplayListItem] = []
        for _ in 0..<4 {
            host.render(at: Time(seconds: 0)) { host in items = list.flatMap { host.readWeakRootOutput($0) }?.items ?? [] }
        }
        return items
    }

    private func reading(_ name: String, _ heard: Heard, _ view: some View) -> some View {
        view.onGeometryChange(for: EdgeInsets.self) { $0.safeAreaInsets } action: { heard.insets[name] = $0 }
    }

    private func insets(_ top: CGFloat, _ leading: CGFloat, _ bottom: CGFloat, _ trailing: CGFloat) -> EdgeInsets {
        EdgeInsets(top: top, leading: leading, bottom: bottom, trailing: trailing)
    }

    @Test func aViewHearsOfTheSafeAreaAtItsEdges() {
        let heard = Heard()
        _ = draw(VStack(spacing: 0) {
            reading("arriba", heard, Color.red.frame(width: 20, height: 20))
            reading("resto", heard, Color.red)
        }.safeAreaPadding(10), width: 200, height: 100)
        #expect(heard.insets["arriba"] == insets(10, 0, 0, 0))
        #expect(heard.insets["resto"] == insets(0, 10, 10, 10))
    }

    @Test func aViewAwayFromTheEdgeHearsOfNone() {
        let heard = Heard()
        _ = draw(reading("a", heard, Color.red).padding(3).safeAreaPadding(10), width: 200, height: 100)
        #expect(heard.insets["a"] == EdgeInsets())
    }

    @Test func aViewPastTheEdgeHearsOfWhatIsLeft() {
        let heard = Heard()
        _ = draw(reading("a", heard, Color.red).padding(3).ignoresSafeArea().safeAreaPadding(10), width: 200, height: 100)
        #expect(heard.insets["a"] == insets(3, 3, 3, 3))
    }

    @Test func theWindowKeepsTheRootOutOfItsSafeArea() {
        let heard = Heard()
        _ = draw(reading("a", heard, Color.red), width: 200, height: 100,
                 safeArea: LayoutInsets(top: 28, leading: 0, bottom: 0, trailing: 0))
        #expect(heard.insets["a"] == insets(28, 0, 0, 0))
        let filled = draw(Color.red.ignoresSafeArea(), width: 200, height: 100,
                          safeArea: LayoutInsets(top: 28, leading: 0, bottom: 0, trailing: 0))
        #expect(filled.contains { $0.size.width == 200 && $0.size.height == 100 && $0.frame.y == 0 })
    }

    @Test func aScrollViewTellsWhatIsCoveredAlongItsAxisOnly() throws {
        let heard = Heard()
        _ = draw(reading("fila", heard, Color.red.frame(height: 300))
            ._scrollable(.vertical, showsIndicators: false, offset: .zero) { _ in }
            .onScrollGeometryChange(for: ScrollGeometry.self) { $0 } action: { heard.geometry = $1 }
            .safeAreaPadding(10), width: 200, height: 100)
        let geometry = try #require(heard.geometry)
        #expect(geometry.contentInsets == insets(10, 0, 10, 0))
        #expect(geometry.contentOffset == CGPoint(x: 0, y: -10))
        #expect(geometry.containerSize == CGSize(width: 180, height: 80))
        #expect(geometry.visibleRect == CGRect(x: 0, y: -10, width: 180, height: 100))
        #expect(geometry.bounds == CGRect(x: 0, y: -10, width: 180, height: 80))
        // What scrolls has nothing safe or not along the way it moves.
        #expect(heard.insets["fila"] == insets(0, 10, 0, 10))
    }

    @Test func whatScrollsShowsBehindTheSafeArea() {
        func clip(_ view: some View) -> LayoutRect? {
            draw(view.safeAreaPadding(10), width: 200, height: 100).first { if case .beginClip? = $0.content { true } else { false } }
                .map { LayoutRect(x: $0.frame.x, y: $0.frame.y, width: $0.size.width, height: $0.size.height) }
        }
        let scroll = Color.red.frame(height: 300)._scrollable(.vertical, showsIndicators: false, offset: .zero) { _ in }
        #expect(clip(scroll) == LayoutRect(x: 0, y: 0, width: 200, height: 100))
        #expect(clip(scroll.transformEnvironment(\._scrollSettings) { $0.staysInSafeArea = true })
            == LayoutRect(x: 10, y: 10, width: 180, height: 80))
    }

    @Test func theGeometryOfAScrollViewIsToldAtFirst() {
        let heard = Heard()
        _ = draw(Color.red.frame(height: 300)
            ._scrollable(.vertical, showsIndicators: false, offset: LayoutPoint(x: 0, y: 40)) { _ in }
            .onScrollGeometryChange(for: Int.self) { Int($0.contentOffset.y) } action: { heard.changes.append("\($0) \($1)") }
            .onScrollPhaseChange { heard.changes.append("\($0) \($1)") }, width: 200, height: 100)
        #expect(Set(heard.changes) == ["40 40", "idle idle"])
        #expect(heard.changes.count == 2)
    }

    @Test func theKnobOfABarSaysHowMuchShows() {
        let bar = ScrollBar(isVertical: true, track: LayoutRect(x: 105, y: 10, width: 15, height: 100), proportion: 1.0 / 3,
                            position: 0.5, hasTrack: true, isDark: false)
        let items = bar.items { DisplayListItem(frame: $0.origin, size: $0.size, version: DisplayVersion(value: 1), identity: 1,
                                                payload: 5, content: $1) }
        #expect(items.last.map { LayoutRect(origin: $0.frame, size: $0.size) } == LayoutRect(x: 109, y: 45, width: 8, height: 30))
        #expect(bar.position(at: 18) == 0)
        #expect(bar.position(at: 50) == 0.5)
        #expect(bar.position(at: 82) == 1)
    }
}
