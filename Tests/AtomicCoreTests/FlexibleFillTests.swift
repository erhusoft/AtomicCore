import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Mounted {
    let host = GraphHost(sharedGraph: Graph())
    private var outputs: ViewOutputs?

    init<V: View>(_ view: V) {
        host.onInstantiateOutputs = { [unowned self] h in
            outputs = h.makeRootView(view) { value, inputs in V._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        host.render(at: Time(seconds: 0)) { _ in }
    }

    var items: [DisplayListItem] {
        outputs?[DisplayListOutputKey.self]?.value.items ?? []
    }

    var texts: [LayoutPoint] {
        items.compactMap { if case .text = $0.content { return $0.frame } else { return nil } }
    }

    /// The regions of everything that is not text.
    var fills: [LayoutRect] {
        items.compactMap {
            if case .text = $0.content { return nil }
            return LayoutRect(origin: $0.frame, size: $0.size)
        }
    }
}

private let size = Text("a").sizeThatFits(proposal: ProposedLayoutSize.unspecified)

@Suite(.serialized) @MainActor
 struct FlexibleFillTests {
    @Test func maxWidthInfinityTakesTheProposedWidth() {
        let view = Mounted(VStack {
            Text("a").frame(maxWidth: .infinity, alignment: .trailing)
        }.frame(width: 200))
        #expect(view.texts == [LayoutPoint(x: 200 - size.width, y: 0)])
    }

    @Test func maxHeightInfinityTakesTheProposedHeight() {
        let view = Mounted(Text("a").frame(maxHeight: .infinity, alignment: .bottom).frame(height: 100))
        #expect(view.texts.first?.y == 100 - size.height)
    }

    @Test func aFlexibleViewTakesWhatTheOthersLeave() {
        let view = Mounted(HStack(spacing: 0) {
            Text("a")
            Text("b").frame(maxWidth: .infinity, alignment: .trailing)
        }.frame(width: 100))
        #expect(view.texts.last?.x == 100 - size.width)
    }

    @Test func colorsAndShapesFillTheirRegion() {
        let color = Mounted(Color.red.frame(width: 80, height: 30))
        #expect(color.fills == [LayoutRect(x: 0, y: 0, width: 80, height: 30)])
        let shape = Mounted(HStack(spacing: 0) { Text("a"); Rectangle().fill(Color.red) }.frame(width: 100, height: 40))
        #expect(shape.fills == [LayoutRect(x: size.width, y: 0, width: 100 - size.width, height: 40)])
    }

    @Test func aShapeLayeredBehindTextGrowsToItsSize() {
        let view = Mounted(ZStack {
            RoundedRectangle(cornerRadius: 4).fill(Color.blue)
            Text("a long label").padding(10)
        })
        let label = Text("a long label").sizeThatFits(proposal: ProposedLayoutSize.unspecified)
        #expect(view.fills == [LayoutRect(x: 0, y: 0, width: label.width + 20, height: label.height + 20)])
    }

    @Test func aBackgroundShapeMatchesItsContent() {
        let view = Mounted(Text("a").padding(5).background(RoundedRectangle(cornerRadius: 2).fill(Color.blue)))
        #expect(view.fills == [LayoutRect(x: 0, y: 0, width: size.width + 10, height: size.height + 10)])
    }
}
