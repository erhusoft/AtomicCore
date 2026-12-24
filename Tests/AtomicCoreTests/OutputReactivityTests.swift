import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Probe {
    var change: (() -> Void)?
}

/// Builds `content` from a flag that starts false and that `probe.change` sets to true.
private struct Stateful<Content: View>: _RemoveGlobalActorIsolation, View {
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

    var strings: [String] {
        items.map { item in
            if case let .text(string, _, _, _, _, _, _, _, _) = item.content { return string }
            return "?"
        }
    }

    var size: LayoutSize {
        render()
        return outputs?[LayoutOutputKey.self]?.value.engine.size(ProposedLayoutSize.unspecified)
            ?? LayoutSize(width: 0, height: 0)
    }
}

/// Mounts `content(false)`, changes the state and checks that the output matches a fresh mount of `content(true)`.
private func expectRedraw<Content: View>(
    sourceLocation: SourceLocation = #_sourceLocation,
    _ content: @escaping (Bool) -> Content
) {
    let probe = Probe()
    let view = Mounted(Stateful(probe: probe, content: content))
    let expected = Mounted(Stateful(changed: true, probe: Probe(), content: content))
    let before = view.items
    #expect(!before.isEmpty, sourceLocation: sourceLocation)

    probe.change?()

    let after = view.items
    #expect(after.map(\.frame) == expected.items.map(\.frame), sourceLocation: sourceLocation)
    #expect(after.map(\.size) == expected.items.map(\.size), sourceLocation: sourceLocation)
    #expect(after.map(\.content) == expected.items.map(\.content), sourceLocation: sourceLocation)
    #expect(view.size == expected.size, sourceLocation: sourceLocation)
    #expect(after != before, "the list must compare as changed", sourceLocation: sourceLocation)
}

private func label(_ changed: Bool) -> String { changed ? "a much longer label" : "a" }

@Suite(.serialized) @MainActor
 struct OutputReactivityTests {
    @Test func text() { expectRedraw { Text(label($0)) } }

    @Test func color() { expectRedraw { $0 ? Color.blue : Color.red } }

    @Test func image() { expectRedraw { Image(systemName: label($0)) } }

    @Test func verticalStack() { expectRedraw { c in VStack { Text(label(c)); Text("fixed") } } }

    @Test func horizontalStack() { expectRedraw { c in HStack { Text(label(c)); Text("fixed") } } }

    @Test func stackSpacing() { expectRedraw { c in VStack(spacing: c ? 20 : 2) { Text("a"); Text("b") } } }

    @Test func depthStack() { expectRedraw { c in ZStack { Text(label(c)); Text("fixed") } } }

    @Test func manyChildren() {
        expectRedraw { c in VStack { Text("1"); Text("2"); Text("3"); Text("4"); Text("5"); Text(label(c)) } }
    }

    @Test func conditionalInsideStack() {
        expectRedraw { c in VStack { if c { Text("second") } else { Text("first") }; Text("fixed") } }
    }

    @Test func padding() {
        expectRedraw { c in Text("a").padding(c ? 10 : 2) }
    }

    @Test func frame() {
        expectRedraw { c in Color.red.frame(width: c ? 40 : 10, height: 10) }
    }

    @Test func opacity() { expectRedraw { c in Color.red.opacity(c ? 0.25 : 0.75) } }

    @Test func background() { expectRedraw { c in Text(label(c)).background(Color.blue) } }

    @Test func overlay() { expectRedraw { c in Color.blue.overlay(Text(label(c))) } }

    @Test func anyView() { expectRedraw { c in AnyView(Text(label(c))) } }

    @Test func lazyVertical() { expectRedraw { c in LazyVStack { Text(label(c)) } } }

    @Test func lazyHorizontal() { expectRedraw { c in LazyHStack { Text(label(c)) } } }

    @Test func group() { expectRedraw { c in Group { Text(label(c)) } } }

    @Test func anyViewOfAnotherType() { expectRedraw { c in c ? AnyView(Color.red) : AnyView(Text("a")) } }

    @Test func geometryReader() { expectRedraw { c in GeometryReader { _ in Text(label(c)) } } }

    @Test func shape() { expectRedraw { c in Capsule().fill(c ? Color.blue : Color.red) } }

    @Test func modifiedContentInsideStacks() {
        expectRedraw { c in VStack { HStack { Text(label(c)).padding(4); Text("fixed") }; Text("below") } }
    }
}
