import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Probe {
    var setLabel: ((String) -> Void)?
    var toggle: (() -> Void)?
}

private struct Passthrough: ViewModifier {
    func body(content: Content) -> some View { content }
}

private struct Titled: ViewModifier {
    var title: String
    func body(content: Content) -> some View {
        VStack {
            Text(title)
            content
        }
    }
}

private struct Toggling: ViewModifier {
    @State var shown = true
    let probe: Probe
    func body(content: Content) -> some View {
        probe.toggle = { shown.toggle() }
        return VStack {
            if shown { content } else { Text("hidden") }
        }
    }
}

private struct Padded: ViewModifier {
    func body(content: Content) -> some View { content.padding(5) }
}

/// A primitive modifier without graph code.
private struct Inert: ViewModifier {
    typealias Body = Never
}

private struct Labelled<Content: View>: View {
    @State var label = "a"
    let probe: Probe
    let content: (String) -> Content

    var body: some View {
        probe.setLabel = { label = $0 }
        return content(label)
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
}

@Suite(.serialized) @MainActor
 struct CustomModifierTests {
    @Test func theContentIsDrawn() {
        #expect(Mounted(Text("a").modifier(Passthrough())).strings == ["a"])
    }

    @Test func theBodyWrapsTheContent() {
        #expect(Mounted(Text("a").modifier(Titled(title: "t"))).strings == ["t", "a"])
    }

    @Test func nestedAndRepeatedModifiersKeepTheirOwnContent() {
        let view = Text("a").modifier(Titled(title: "inner")).modifier(Passthrough()).modifier(Titled(title: "outer"))
        #expect(Mounted(view).strings == ["outer", "inner", "a"])
    }

    @Test func contentAndModifierFollowState() {
        let probe = Probe()
        let view = Mounted(Labelled(probe: probe) { Text($0).modifier(Titled(title: "title \($0)")) })
        probe.setLabel?("b")
        #expect(view.strings == ["title b", "b"])
    }

    @Test func stateOfTheModifierIsKeptAndContentCanReturn() {
        let probe = Probe()
        let view = Mounted(Labelled(probe: probe) { Text($0).modifier(Toggling(probe: probe)) })
        probe.toggle?()
        #expect(view.strings == ["hidden"])
        probe.setLabel?("b")
        probe.toggle?()
        #expect(view.strings == ["b"])
    }

    @Test func modifiersInTheBodyApplyToTheContent() {
        let plain = Mounted(Text("a")).items[0].frame
        let padded = Mounted(Text("a").modifier(Padded())).items[0].frame
        #expect(padded.x == plain.x + 5)
        #expect(padded.y == plain.y + 5)
    }

    @Test func primitiveModifiersWithoutGraphCodeKeepTheContent() {
        #expect(Mounted(Text("a").modifier(Inert())).strings == ["a"])
    }

    @Test func hiddenDrawsNothingAndCanShowAgain() {
        let probe = Probe()
        let view = Mounted(Labelled(probe: probe) { Text("x").hidden($0 == "a") })
        #expect(view.strings == [])
        probe.setLabel?("b")
        #expect(view.strings == ["x"])
    }

    @Test func offsetMovesTheContent() {
        let plain = Mounted(Text("a")).items[0].frame
        let moved = Mounted(Text("a").offset(x: 3, y: 4)).items[0].frame
        #expect(moved.x == plain.x + 3)
        #expect(moved.y == plain.y + 4)
    }
}
