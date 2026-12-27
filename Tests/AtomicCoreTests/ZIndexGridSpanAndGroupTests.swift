import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

/// Mounts a view once and reads what it draws.
private final class Drawn<V: View> {
    let host = GraphHost(sharedGraph: Graph())
    private var outputs: ViewOutputs?

    init(_ view: V) {
        host.onInstantiateOutputs = { [unowned self] h in
            outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        host.render(at: Time(seconds: 1)) { _ in }
    }

    var items: [DisplayListItem] { outputs?[DisplayListOutputKey.self]?.value.items ?? [] }

    /// The red channel of each filled rectangle, in drawing order, with its frame.
    var fills: [(red: Double, x: Double, y: Double, width: Double, height: Double)] {
        items.compactMap { item in
            guard case let .fillRect(red, _, _, _)? = item.content else { return nil }
            return (red, Double(item.frame.x), Double(item.frame.y), Double(item.size.width), Double(item.size.height))
        }
    }
}

private func swatch(_ red: Double) -> some View {
    Color(red: red, green: 0, blue: 0).frame(width: 10, height: 10)
}

@Suite(.serialized) @MainActor
 struct ZIndexTests {
    @Test func aHigherZIndexIsDrawnLaterInALayerStack() {
        let view = Drawn(ZStack {
            swatch(0.1).zIndex(2)
            swatch(0.2)
            swatch(0.3).zIndex(-1)
            swatch(0.4).zIndex(2)
        })
        // Stable: the two at 2 keep their order.
        #expect(view.fills.map { $0.red } == [0.3, 0.2, 0.1, 0.4])
    }

    @Test func zIndexChangesOnlyTheOrderOfDrawingNotThePlaces() {
        let view = Drawn(VStack(spacing: 0) {
            swatch(0.1).zIndex(1)
            swatch(0.2)
        })
        #expect(view.fills.map { $0.red } == [0.2, 0.1])
        #expect(view.fills.map { $0.y } == [10, 0])
    }

    @Test func zIndexReachesThroughModifiersAppliedAfterIt() {
        let view = Drawn(HStack(spacing: 0) {
            swatch(0.1).zIndex(1).padding(2).opacity(1)
            swatch(0.2)
        })
        #expect(view.fills.map { $0.red } == [0.2, 0.1])
    }

    @Test func theOutermostZIndexWins() {
        let view = Drawn(ZStack {
            swatch(0.1).zIndex(5).zIndex(-5)
            swatch(0.2)
        })
        #expect(view.fills.map { $0.red } == [0.1, 0.2])
    }
}

@Suite(.serialized) @MainActor
 struct GridCellColumnsTests {
    @Test func aCellSpansTheColumnsItAsksFor() {
        let view = Drawn(Grid(alignment: .topLeading, horizontalSpacing: 4, verticalSpacing: 0) {
            GridRow {
                Color(red: 0.1, green: 0, blue: 0).frame(width: 10, height: 10)
                Color(red: 0.2, green: 0, blue: 0).frame(width: 20, height: 10)
                Color(red: 0.3, green: 0, blue: 0).frame(width: 30, height: 10)
            }
            GridRow {
                Color(red: 0.4, green: 0, blue: 0).frame(height: 10).gridCellColumns(2)
                Color(red: 0.5, green: 0, blue: 0).frame(width: 5, height: 10)
            }
        })
        let fills = view.fills
        #expect(fills.map { $0.red } == [0.1, 0.2, 0.3, 0.4, 0.5])
        // The spanning cell takes the first two columns and the space between them.
        #expect(fills[3].x == 0 && fills[3].width == 34 && fills[3].y == 10)
        // The next cell starts at the third column.
        #expect(fills[4].x == 38)
    }

    /// The columns under a wide cell that have nothing else in them take their part of what the others leave, as in
    /// SwiftUI of macOS 15.8.3 [O: AtomicUI/Probes, `random-grids`].
    @Test func theColumnsOnlyUnderAWideCellShareWhatIsLeft() {
        let view = Drawn(Grid(horizontalSpacing: 0, verticalSpacing: 0) {
            GridRow {
                Color(red: 0.1, green: 0, blue: 0).frame(minWidth: 20, maxWidth: 40, maxHeight: .infinity)
                Color(red: 0.2, green: 0, blue: 0).frame(width: 20).frame(maxHeight: .infinity).gridCellUnsizedAxes(.vertical)
                Color(red: 0.3, green: 0, blue: 0).frame(minWidth: 20, maxWidth: 80, minHeight: 30, maxHeight: 50)
                Color(red: 0.4, green: 0, blue: 0).frame(maxWidth: 60, minHeight: 10, maxHeight: 30).gridCellColumns(3)
            }
        }.frame(width: 200, height: 150))
        let widths = view.fills.map { ($0.width * 10).rounded() / 10 }
        #expect(widths == [28.9, 20, 33.3, 60])
    }

    /// A cell over several columns does not widen them: it keeps aside what they lack, and at the end that goes to the
    /// columns under it that are empty, not to the one with a cell of its own, as in SwiftUI of macOS 15.8.3
    /// [O: AtomicUI/Probes, `random-grids`].
    @Test func whatAWideCellLacksGoesToTheEmptyColumnsUnderIt() {
        func swatch(_ red: Double, _ width: (CGFloat, CGFloat), _ height: (CGFloat, CGFloat)) -> some View {
            Color(red: red, green: 0, blue: 0).frame(minWidth: width.0, idealWidth: width.0 + 10, maxWidth: width.1,
                                                     minHeight: height.0, idealHeight: height.0 + 10, maxHeight: height.1)
        }
        let view = Drawn(Grid(alignment: .bottomTrailing, horizontalSpacing: 0, verticalSpacing: 0) {
            swatch(0.1, (20, .infinity), (0, 20))
            GridRow { swatch(0.2, (20, 40), (0, 60)).gridCellColumns(3) }
            GridRow { swatch(0.3, (30, 30), (10, 70)) }
        }.frame(width: 200, height: 150))
        let frames = view.fills.map { [$0.x, $0.y, $0.width, $0.height].map { ($0 * 10).rounded() / 10 } }
        #expect(frames == [[0, 15, 200, 20], [160, 35, 40, 50], [0, 85, 30, 50]])
    }

    /// A cell over no column is where the next one is, and is not aligned; what it lacks is kept aside, and widens a
    /// cell measured later over its column, as in SwiftUI of macOS 15.8.3 [O: AtomicUI/Probes, `grids`].
    @Test func aCellOverNoColumnIsWhereTheNextOneIs() {
        func fill(_ red: Double) -> some View {
            Color(red: red, green: 0, blue: 0).frame(minWidth: 0, idealWidth: 10, maxWidth: .infinity,
                                                     minHeight: 0, idealHeight: 10, maxHeight: .infinity)
        }
        func fixed(_ red: Double, _ width: CGFloat, _ height: CGFloat) -> some View {
            Color(red: red, green: 0, blue: 0).frame(width: width, height: height)
        }
        let view = Drawn(Grid(horizontalSpacing: 0, verticalSpacing: 0) {
            GridRow { fill(0.1); fixed(0.2, 30, 10); fill(0.3) }
            GridRow { fixed(0.4, 40, 10); fixed(0.5, 70, 20).gridCellColumns(0); fill(0.6) }
        }.frame(width: 200, height: 150))
        let frames = view.fills.map { [$0.x, $0.y, $0.width, $0.height].map { ($0 * 10).rounded() / 10 } }
        #expect(frames == [[-20, 0, 85, 75], [85, 32.5, 30, 10], [135, 0, 85, 75],
                           [2.5, 107.5, 40, 10], [65, 75, 70, 20], [65, 75, 70, 75]])
    }
}

@Suite(.serialized) @MainActor
 struct CompositingGroupTests {
    private func opened(_ items: [DisplayListItem]) -> [String] {
        items.compactMap { item in
            switch item.content {
            case let .beginOpacity(alpha)?: "opacity \(alpha)"
            case .beginGroup?: "group"
            case .endEffect?: "end"
            case .fillRect?: "fill"
            default: nil
            }
        }
    }

    @Test func aCompositingGroupDrawsItsContentAsOneLayer() {
        let view = Drawn(ZStack { swatch(0.1); swatch(0.2) }.compositingGroup())
        #expect(opened(view.items) == ["group", "fill", "fill", "end"])
    }

    @Test func aDrawingGroupDrawsItsContentAsOneLayer() {
        let view = Drawn(ZStack { swatch(0.1); swatch(0.2) }.drawingGroup())
        #expect(opened(view.items) == ["group", "fill", "fill", "end"])
    }

    @Test func anOpacityAfterAGroupFadesTheWholeLayer() {
        let view = Drawn(ZStack { swatch(0.1); swatch(0.2) }.compositingGroup().opacity(0.5))
        #expect(opened(view.items) == ["opacity 0.5", "group", "fill", "fill", "end", "end"])
    }
}
