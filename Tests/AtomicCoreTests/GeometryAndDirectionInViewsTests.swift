import Testing
import Foundation
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private func rects<V: View>(_ view: V) -> [LayoutRect] {
    let host = GraphHost(sharedGraph: Graph())
    var outputs: ViewOutputs?
    host.onInstantiateOutputs = { h in
        outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
    }
    host.instantiateIfNeeded()
    // A reader learns where it is drawn at one render and builds its content again at the next.
    for frame in 0..<3 { host.render(at: Time(seconds: Double(frame) * 0.1)) { _ in } }
    let items = withExtendedLifetime(host) { outputs?[DisplayListOutputKey.self]?.value.items ?? [] }
    return items.compactMap { item in
        if case .fillRect? = item.content { LayoutRect(origin: item.frame, size: item.size) } else { nil }
    }
}

private func box(_ width: Double, _ height: Double = 10) -> some View {
    Color(red: 1, green: 0, blue: 0).frame(width: width, height: height)
}

/// Draws a box whose width tells which values the environment holds.
private struct EnvironmentProbe: View {
    @Environment(\.headerProminence) private var header
    @Environment(\.buttonSizing) private var sizing
    @Environment(\.horizontalSizeClass) private var horizontal
    @Environment(\.verticalSizeClass) private var vertical
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        var width = 100.0
        if header == .increased { width += 1 }
        if sizing == .fitted { width += 2 }
        if horizontal == .compact { width += 4 }
        if vertical == .compact { width += 8 }
        if direction == .rightToLeft { width += 16 }
        return box(width)
    }
}

@Suite(.serialized) @MainActor
 struct GeometryAndDirectionInViewsTests {
    @Test func readersMeasureInNamedGlobalAndLocalSpaces() {
        let view = VStack(spacing: 0) {
            box(5, 7)
            HStack(spacing: 0) {
                box(13)
                GeometryReader { proxy in
                    let named = proxy.frame(in: NamedCoordinateSpace.named("outer"))
                    let global = proxy.frame(in: CoordinateSpace.global)
                    let local = proxy.frame(in: LocalCoordinateSpace.local)
                    let bounds = proxy.bounds(of: .named("outer")) ?? .zero
                    Color(red: 0, green: 1, blue: 0)
                        .frame(width: named.origin.x + local.origin.x + 1, height: global.origin.y + 1)
                        .offset(x: -bounds.origin.x, y: -bounds.origin.y)
                }
                .frame(width: 50, height: 50)
            }
        }
        ._assignCoordinateSpace(name: "outer")
        .padding(3)
        let reader = rects(view).last
        // Named: 13 from the outer space's left; global: 3 + 7 from the top; local: 0.
        #expect(reader?.size == LayoutSize(width: 14, height: 11))
        // The outer space starts 13 to the left of and 7 above the reader.
        #expect(reader?.origin == LayoutPoint(x: 3 + 13 + 13, y: 3 + 7 + 7))
    }

    @Test func anchorsResolveInTheReadersSpace() {
        let source = Anchor<LayoutPoint>.Source.unitPoint(.center)
        let anchor = source.anchor(in: LayoutRect(x: 10, y: 20, width: 40, height: 60))
        #expect(anchor.value == LayoutPoint(x: 30, y: 50))
        #expect(Anchor<LayoutRect>.Source.bounds.anchor(in: LayoutRect(x: 1, y: 2, width: 3, height: 4)).value
            == LayoutRect(x: 1, y: 2, width: 3, height: 4))
    }

    @Test func rightToLeftRowsStartFromTheTrailingSide() {
        let row = HStack(spacing: 0) {
            box(10)
            box(20)
        }
        let leftToRight = rects(row).sorted { $0.origin.x < $1.origin.x }.map(\.width)
        let rightToLeft = rects(row.environment(\.layoutDirection, .rightToLeft)).sorted { $0.origin.x < $1.origin.x }
        #expect(leftToRight == [10, 20])
        #expect(rightToLeft.map(\.width) == [20, 10])
        #expect(rightToLeft.map(\.origin.x) == [0, 20])
        // Stack layouts follow the direction too.
        let layout = rects(HStackLayout(spacing: 0) { box(10); box(20) }.environment(\.layoutDirection, .rightToLeft))
        #expect(layout.sorted { $0.origin.x < $1.origin.x }.map(\.width) == [20, 10])
    }

    @Test func environmentValuesForLayoutReachTheViewsInside() {
        #expect(rects(EnvironmentProbe()).first?.width == 100)
        let all = EnvironmentProbe()
            .headerProminence(.increased)
            .buttonSizing(.fitted)
            .environment(\.horizontalSizeClass, .compact)
            .environment(\.verticalSizeClass, .compact)
            .environment(\.layoutDirection, .rightToLeft)
        #expect(rects(all).first?.width == 131)
    }

    @Test func edgesPickWhereSpaceGoes() {
        #expect(rects(box(10).padding(.leading, 5)).first?.origin == LayoutPoint(x: 5, y: 0))
        #expect(rects(box(10).padding(Edge.Set.vertical, 4)).first?.origin == LayoutPoint(x: 0, y: 4))
        #expect(rects(box(10).padding(.horizontal, 2).padding(.top, 1)).first?.origin == LayoutPoint(x: 2, y: 1))
        #expect(Edge.Set(.leading).contains(.leading) && !Edge.Set.vertical.contains(.leading))
        #expect(HorizontalEdge.Set.all.contains(.trailing) && VerticalEdge.Set.all.contains(.bottom))
        #expect(Axis.Set.horizontal.contains(.horizontal) && !Axis.Set.horizontal.contains(.vertical))
    }
}
