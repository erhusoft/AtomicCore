import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Probe {
    var change: (() -> Void)?
}

private struct Changing<Content: View>: View {
    @State var changed = false
    let probe: Probe
    let content: (Bool) -> Content

    var body: some View {
        probe.change = { changed = true }
        return content(changed)
    }
}

private final class Mounted {
    let host = GraphHost(sharedGraph: Graph())
    private var outputs: ViewOutputs?
    private var frame = 0.0

    init<V: View>(_ view: V) {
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

    var items: [DisplayListItem] {
        render()
        return outputs?[DisplayListOutputKey.self]?.value.items ?? []
    }

    /// The position of each text, by its string.
    var positions: [String: LayoutPoint] {
        var result: [String: LayoutPoint] = [:]
        for item in items {
            if case let .text(string, _, _, _, _, _, _, _, _) = item.content { result[string] = item.frame }
        }
        return result
    }

    var size: LayoutSize {
        render()
        return outputs?[LayoutOutputKey.self]?.value.engine.size(ProposedLayoutSize.unspecified)
            ?? LayoutSize(width: 0, height: 0)
    }
}

private func width(_ string: String) -> Double {
    Text(string).sizeThatFits(proposal: ProposedLayoutSize.unspecified).width
}

@Suite(.serialized) @MainActor
 struct GridColumnTests {
    @Test func rowsShareTheWidthOfEachColumn() {
        let view = Mounted(Grid(alignment: .topLeading, horizontalSpacing: 4, verticalSpacing: 0) {
            GridRow { Text("a long name"); Text("b") }
            GridRow { Text("c"); Text("d") }
        })
        let second = width("a long name") + 4
        #expect(view.positions["b"]?.x == CGFloat(second))
        #expect(view.positions["d"]?.x == CGFloat(second))
        #expect(view.size.width == CGFloat(second + width("b")))
        #expect(view.size.height == CGFloat(2 * wholePixels(bodyLineHeight)))
    }

    @Test func cellsAlignInsideTheirColumn() {
        let view = Mounted(Grid(alignment: .topTrailing, horizontalSpacing: 0, verticalSpacing: 0) {
            GridRow { Text("wider") }
            GridRow { Text("x") }
        })
        #expect(view.positions["x"]?.x == CGFloat(width("wider") - width("x")))
    }

    @Test func rowsFromForEachShareColumnsWithTheOthersAndFollowState() {
        let probe = Probe()
        let view = Mounted(Changing(probe: probe) { changed in
            Grid(alignment: .topLeading, horizontalSpacing: 4, verticalSpacing: 0) {
                GridRow { Text("head"); Text("h2") }
                ForEach(changed ? ["a much longer row"] : ["row"], id: \.self) { name in
                    GridRow { Text(name); Text("v") }
                }
            }
        })
        #expect(view.positions["h2"]?.x == CGFloat(width("head") + 4))
        #expect(view.positions["v"]?.x == CGFloat(width("head") + 4))
        probe.change?()
        #expect(view.positions["h2"]?.x == CGFloat(width("a much longer row") + 4))
        #expect(view.positions["v"]?.x == CGFloat(width("a much longer row") + 4))
    }

    @Test func aViewThatIsNotARowSpansTheGrid() {
        let view = Mounted(Grid(alignment: .topLeading, horizontalSpacing: 4, verticalSpacing: 0) {
            Text("a title over the whole grid")
            GridRow { Text("a"); Text("b") }
        })
        #expect(view.positions["a"]?.y == CGFloat(wholePixels(bodyLineHeight)))
        // What the title needs beyond the columns is shared out among them.
        let lacking = width("a title over the whole grid") - width("a") - width("b") - 4
        #expect(view.positions["b"]?.x == CGFloat(width("a") + lacking / 2 + 4))
    }

    @Test func aNarrowGridWrapsInsideItsColumns() {
        let view = Mounted(Grid(alignment: .topLeading, horizontalSpacing: 0, verticalSpacing: 0) {
            GridRow { Text("word word word"); Text("z") }
            GridRow { Text("next"); Text("y") }
        }.frame(width: 80, alignment: .topLeading))
        #expect((view.positions["next"]?.y ?? 0) > bodyLineHeight)
        #expect((view.positions["z"]?.x ?? 100) < 80)
    }

    @Test func aModifierOnARowGoesToEachOfItsCells() {
        let view = Mounted(Grid(alignment: .topLeading, horizontalSpacing: 0, verticalSpacing: 0) {
            GridRow { Text("a"); Text("b") }.padding(5)
        })
        #expect(view.positions["a"] == LayoutPoint(x: 5, y: 5))
        #expect(view.positions["b"] == LayoutPoint(x: CGFloat(width("a") + 15), y: 5))
    }

    @Test func aRowOutsideOfAGridIsAGroup() {
        let view = Mounted(VStack(alignment: .leading, spacing: 0) { GridRow { Text("a"); Text("b") } })
        #expect(view.positions["b"]?.x == 0)
        #expect(view.positions["b"]?.y == CGFloat(wholePixels(bodyLineHeight)))
    }
}

/// What a view that is not there does among others [O: AtomicUI/Probes, `empties`].
@Suite(.serialized) @MainActor
 struct AbsentViewTests {
    private func x<Middle: View>(@ViewBuilder _ middle: () -> Middle) -> CGFloat? {
        Mounted(HStack(spacing: 10) { Text("a"); middle(); Text("b") }).positions["b"].map { $0.x - CGFloat(width("a")) }
    }

    @Test func itTakesNoPlaceWhateverIsAroundIt() {
        let nothing: Int? = nil
        #expect(x { EmptyView() } == 10)
        #expect(x { if let nothing { Text("\(nothing)") } } == 10)
        #expect(x { AnyView(EmptyView().padding(5)).frame(width: 30) } == 10)
        #expect(x { EmptyView().clipShape(Circle()).shadow(radius: 3).onTapGesture {} } == 10)
        #expect(x { EmptyView().safeAreaInset(edge: .top) { Text("c") } } == 10)
    }

    @Test func aContainerOfNoneIsThere() {
        #expect(x { HStack {} } == 20)
        #expect(x { ZStack { EmptyView(); EmptyView() } } == 20)
        #expect(x { GeometryReader { _ in EmptyView() }.frame(width: 7) } == 27)
        #expect(x { EmptyView().onGeometryChange(for: CGFloat.self) { $0.size.width } action: { _ in } } == 20)
    }

    /// What `onGeometryChange` is around does not know the stack around it, as in a `ZStack`: a divider in a row is a
    /// line across, not one up and down.
    @Test func aDividerWhoseGeometryIsHeardDoesNotKnowItsRow() {
        #expect(x { _AxisDivider() } == 21)
        #expect((x { _AxisDivider().onGeometryChange(for: CGFloat.self) { $0.size.width } action: { _ in } } ?? 0) > 21)
    }
}

@Suite(.serialized) @MainActor
 struct ViewportTests {
    @Test func theRootFillsAndCentresInTheViewport() {
        let view = Mounted(Text("a"))
        #expect(view.positions["a"] == LayoutPoint(x: 0, y: 0))
        view.host.setViewportSize(LayoutSize(width: 108, height: 120))
        #expect(view.positions["a"] == LayoutPoint(x: (108 - wholePixels(bodyCharacterWidth)) / 2, y: (120 - wholePixels(bodyLineHeight)) / 2))
        view.host.setViewportSize(LayoutSize(width: 208, height: 220))
        #expect(view.positions["a"] == LayoutPoint(x: (208 - wholePixels(bodyCharacterWidth)) / 2, y: (220 - wholePixels(bodyLineHeight)) / 2))
    }

    @Test func flexibleContentFollowsTheViewport() {
        let view = Mounted(HStack { Text("a"); Spacer(); Text("b") })
        view.host.setViewportSize(LayoutSize(width: 300, height: 20))
        #expect(view.positions["b"]?.x == CGFloat(300 - width("b")))
    }
}
