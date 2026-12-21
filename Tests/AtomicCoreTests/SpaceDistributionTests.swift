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

    func frame(of string: String) -> LayoutRect? {
        for item in items {
            if case let .text(drawn, _, _, _, _, _, _, _, _) = item.content, drawn == string {
                return LayoutRect(origin: item.frame, size: item.size)
            }
        }
        return nil
    }

    var size: LayoutSize {
        render()
        return outputs?[LayoutOutputKey.self]?.value.engine.size(ProposedLayoutSize.unspecified)
            ?? LayoutSize(width: 0, height: 0)
    }
}

private func ideal(_ string: String) -> LayoutSize {
    Text(string).sizeThatFits(proposal: ProposedLayoutSize.unspecified)
}

@Suite(.serialized) @MainActor
 struct SpacerAndPriorityTests {
    @Test func aSpacerPushesTheRestToTheEnd() {
        let view = Mounted(HStack { Text("a"); Spacer(); Text("b") }.frame(width: 200))
        #expect(view.frame(of: "a")?.minX == 0)
        #expect(view.frame(of: "b")?.minX == 200 - ideal("b").width)
        #expect(view.size.width == 200)
    }

    @Test func aSpacerPushesDownInAColumn() {
        let view = Mounted(VStack(spacing: 0) { Text("a"); Spacer(); Text("b") }.frame(height: 100))
        #expect(view.frame(of: "b")?.minY == 100 - ideal("b").height)
    }

    @Test func spacersShareTheFreeSpace() {
        let view = Mounted(HStack(spacing: 0) { Spacer(); Text("a"); Spacer() }.frame(width: 100))
        #expect(view.frame(of: "a")?.minX == (100 - ideal("a").width) / 2)
    }

    @Test func aSpacerStretchesInsideANestedRow() {
        let view = Mounted(VStack {
            HStack { Text("a"); Spacer(); Text("b") }
            Text("a much longer line that sets the width")
        })
        let width = ideal("a much longer line that sets the width").width
        #expect(view.frame(of: "b")?.maxX == width)
    }

    @Test func spaceFollowsState() {
        let probe = Probe()
        let view = Mounted(Changing(probe: probe) { changed in
            HStack { Text("a"); Spacer(); Text("b") }.frame(width: changed ? 300 : 100)
        })
        #expect(view.frame(of: "b")?.maxX == 100)
        probe.change?()
        #expect(view.frame(of: "b")?.maxX == 300)
    }

    @Test func theHigherPriorityIsServedFirst() {
        let first = "first label here"
        let second = "second label here"
        let width = ideal(second).width + 30
        let view = Mounted(HStack(spacing: 0) { Text(first); Text(second).layoutPriority(1) }.frame(width: width))
        // The first one gets what is left, 30 points, and wraps inside them.
        let left = Text(first).sizeThatFits(proposal: ProposedLayoutSize(width: 30, height: nil))
        // The frame centres the row, so compare the two texts with each other.
        let gap = (view.frame(of: second)?.minX ?? 0) - (view.frame(of: first)?.minX ?? 0)
        #expect(gap == left.width)
    }

    @Test func equalPrioritiesShare() {
        let first = "first label here"
        let second = "other label here"
        let view = Mounted(HStack(spacing: 0) { Text(first); Text(second) }.frame(width: 80))
        #expect(view.frame(of: second)?.minX == 40)
    }
}
