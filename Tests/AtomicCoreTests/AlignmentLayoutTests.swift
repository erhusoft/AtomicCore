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

    var positions: [String: LayoutPoint] {
        render()
        var result: [String: LayoutPoint] = [:]
        for item in outputs?[DisplayListOutputKey.self]?.value.items ?? [] {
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

private let short = "a"
private let long = "a much longer label"

private func textSize(_ string: String) -> LayoutSize {
    Text(string).sizeThatFits(proposal: ProposedLayoutSize.unspecified)
}

private var spare: Double { textSize(long).width - textSize(short).width }

@Suite(.serialized) @MainActor
 struct AlignmentLayoutTests {
    @Test(arguments: [(HorizontalAlignment.leading, 0.0), (.center, 0.5), (.trailing, 1.0)])
    func columnsAlignHorizontally(alignment: HorizontalAlignment, factor: Double) {
        let p = Mounted(VStack(alignment: alignment) { Text(short); Text(long) }).positions
        #expect(p[short]?.x == CGFloat(spare * factor))
        #expect(p[long]?.x == 0)
    }

    @Test(arguments: [(VerticalAlignment.top, 0.0), (.center, 0.5), (.bottom, 1.0)])
    func rowsAlignVertically(alignment: VerticalAlignment, factor: Double) {
        let p = Mounted(HStack(alignment: alignment) { Text("a"); Text("b").padding(10) }).positions
        #expect(p["a"]?.y == CGFloat(20 * factor))
    }

    @Test func rowsOfForEachAlignAgainstTheWholeStack() {
        let p = Mounted(VStack(alignment: .trailing) {
            Text(long)
            ForEach([short], id: \.self) { Text($0) }
        }).positions
        #expect(p[short]?.x == CGFloat(spare))
    }

    @Test func alignmentFollowsState() {
        let probe = Probe()
        let view = Mounted(Changing(probe: probe) { changed in
            VStack(alignment: changed ? .trailing : .leading) { Text(short); Text(long) }
        })
        #expect(view.positions[short]?.x == 0)
        probe.change?()
        #expect(view.positions[short]?.x == CGFloat(spare))
    }

    @Test func layersAreAlignedAndMeasureTheLargestChild() {
        let view = Mounted(ZStack(alignment: .bottomTrailing) { Text(short); Text(long).padding(10) })
        #expect(view.positions[short] == LayoutPoint(x: textSize(long).width + 20 - textSize(short).width, y: 20))
        #expect(view.size == LayoutSize(width: textSize(long).width + 20, height: textSize(long).height + 20))
    }

    @Test func aFixedFrameAlignsItsContent() {
        let size = textSize(short)
        let centered = Mounted(Text(short).frame(width: 100, height: 60)).positions
        #expect(centered[short] == LayoutPoint(x: (100 - size.width) / 2, y: (60 - size.height) / 2))
        let corner = Mounted(Text(short).frame(width: 100, height: 60, alignment: .topLeading)).positions
        #expect(corner[short] == LayoutPoint(x: 0, y: 0))
    }

    @Test func aSpacerKeepsItsMinimumLengthAlongTheStack() {
        let size = textSize(short)
        let row = Mounted(HStack(spacing: 0) { Text(short); Spacer(minLength: 30); Text("b") })
        #expect(row.positions["b"] == LayoutPoint(x: size.width + 30, y: 0))
        let column = Mounted(VStack(spacing: 0) { Text(short); Spacer(); Text("b") })
        #expect(column.positions["b"]?.y == size.height + 8)
        #expect(column.size.height == 2 * size.height + 8)
    }
}
