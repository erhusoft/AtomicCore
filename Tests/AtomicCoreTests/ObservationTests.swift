import Testing
import Observation
import AtomicGraph
@_spi(Host) @testable import AtomicCore

@available(macOS 14, *)
@Observable private final class Model {
    var name = "a"
    var unread = 0
    var items = ["x"]
}

private final class Count {
    var bodies = 0
    var binding: Binding<String>?
}

@available(macOS 14, *)
private struct Plain: View {
    let model: Model
    let count: Count

    var body: some View {
        count.bodies += 1
        return Text("plain \(model.name)")
    }
}

@available(macOS 14, *)
private struct FromEnvironment: View {
    @Environment(Model.self) var model
    let count: Count

    var body: some View {
        @Bindable var model = model
        count.binding = $model.name
        return Text("env \(model.name)")
    }
}

@available(macOS 14, *)
private struct Rows: View {
    let model: Model

    var body: some View {
        VStack {
            ForEach(model.items, id: \.self) { item in Text("\(item) \(model.name)") }
        }
    }
}

private struct Labelled: ViewModifier {
    let label: () -> String

    func body(content: Content) -> some View {
        VStack { content; Text(label()) }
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
        _ = texts
    }

    var texts: [String] {
        frame += 0.1
        host.render(at: Time(seconds: frame)) { _ in }
        return (outputs?[DisplayListOutputKey.self]?.value.items ?? []).compactMap {
            if case let .text(string, _, _, _, _, _, _, _, _) = $0.content { return string } else { return nil }
        }
    }
}

@Suite(.serialized) @MainActor
 struct ObservationTests {
    @Test func aViewFollowsOnlyWhatItsBodyReads() {
        guard #available(macOS 14, *) else { return }
        let model = Model()
        let count = Count()
        let view = Mounted(VStack { Plain(model: model, count: count) })
        model.unread = 1
        #expect(view.texts == ["plain a"])
        #expect(count.bodies == 1)
        for name in ["b", "c"] {
            model.name = name
            #expect(view.texts == ["plain \(name)"])
        }
        #expect(count.bodies == 3)
    }

    @Test func theEnvironmentCarriesObservableObjects() {
        guard #available(macOS 14, *) else { return }
        let model = Model()
        let count = Count()
        let view = Mounted(VStack { FromEnvironment(count: count) }.environment(model))
        #expect(view.texts == ["env a"])
        count.binding?.wrappedValue = "b"
        #expect(model.name == "b")
        #expect(view.texts == ["env b"])
    }

    @Test func rowsAndModifiersFollowTooAndSoDoesTheList() {
        guard #available(macOS 14, *) else { return }
        let model = Model()
        let view = Mounted(Rows(model: model).modifier(Labelled { "label \(model.name)" }))
        #expect(view.texts == ["x a", "label a"])
        model.name = "b"
        #expect(view.texts == ["x b", "label b"])
        model.items.append("y")
        #expect(view.texts == ["x b", "y b", "label b"])
    }
}
