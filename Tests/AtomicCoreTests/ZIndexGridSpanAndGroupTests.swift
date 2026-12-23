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
