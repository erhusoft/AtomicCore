#if canImport(Combine)
import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Model: ObservableObject {
    @Published var name = "a"
    @Published var count = 0
}

private final class Probe {
    var model: Model?
    var binding: Binding<String>?
    var created = 0
    var redraw: (() -> Void)?
}

private struct Reader: View {
    @EnvironmentObject var model: Model
    let probe: Probe

    var body: some View {
        probe.model = model
        probe.binding = $model.name
        return Text("env \(model.name) \(model.count)")
    }
}

private struct Watcher: View {
    @ObservedObject var model: Model

    var body: some View {
        Text("seen \(model.name)")
    }
}

private final class Counted: ObservableObject {
    @Published var value = 0
    init(_ probe: Probe) { probe.created += 1 }
}

private struct Owner: View {
    @StateObject var model: Counted
    @State var other = 0
    let probe: Probe

    init(probe: Probe) {
        self.probe = probe
        _model = StateObject(wrappedValue: Counted(probe))
    }

    var body: some View {
        probe.redraw = { other += 1 }
        return Text("own \(model.value) \(other)").onTapGesture { model.value += 1 }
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

    func tap() {
        host.send(.down(LayoutPoint(x: 2, y: 2), time: 0))
        host.send(.up(LayoutPoint(x: 2, y: 2), time: 0.1))
    }
}

private final class Filter: ObservableObject {
    @Published var names = ["one", "two", "three"]
    @Published var selected = "two"
}

private struct FilterRow: View {
    @EnvironmentObject var filter: Filter
    let name: String

    var body: some View {
        Text(filter.selected == name ? "[\(name)]" : name)
    }
}

private struct FilterList: View {
    @EnvironmentObject var filter: Filter

    var body: some View {
        VStack {
            ForEach(filter.names, id: \.self) { FilterRow(name: $0) }
        }
    }
}

@Suite(.serialized) @MainActor
 struct ObservableObjectTests {
    @Test func aRowThatWasRemovedNoLongerFollowsTheObject() {
        let filter = Filter()
        let view = Mounted(FilterList().environmentObject(filter))
        #expect(view.texts == ["one", "[two]", "three"])
        filter.names = ["one"]
        #expect(view.texts == ["one"])
        filter.names = ["one", "two", "three"]
        #expect(view.texts == ["one", "[two]", "three"])
        filter.selected = "three"
        #expect(view.texts == ["one", "two", "[three]"])
    }

    @Test func descendantsReadTheObjectAndFollowItsChanges() {
        let model = Model()
        let probe = Probe()
        let view = Mounted(VStack { VStack { Reader(probe: probe) } }.environmentObject(model))
        #expect(view.texts == ["env a 0"])
        #expect(probe.model === model)
        model.count = 2
        #expect(view.texts == ["env a 2"])
        probe.binding?.wrappedValue = "b"
        #expect(model.name == "b")
        #expect(view.texts == ["env b 2"])
    }

    @Test func theNearestEnvironmentObjectShadowsTheOuterObjectForItsSubtree() {
        let outer = Model()
        outer.name = "outer"
        let inner = Model()
        inner.name = "inner"
        let view = Mounted(VStack {
            Reader(probe: Probe()).environmentObject(inner)
            Reader(probe: Probe())
        }.environmentObject(outer))

        #expect(view.texts == ["env inner 0", "env outer 0"])
        inner.count = 1
        #expect(view.texts == ["env inner 1", "env outer 0"])
        outer.count = 2
        #expect(view.texts == ["env inner 1", "env outer 2"])
    }

    @Test func anObservedObjectRedrawsItsView() {
        let model = Model()
        let view = Mounted(VStack { Watcher(model: model) })
        model.name = "z"
        #expect(view.texts == ["seen z"])
        model.name = "y"
        #expect(view.texts == ["seen y"])
    }

    @Test func aStateObjectIsCreatedOnceAndRedrawsItsView() {
        let probe = Probe()
        let view = Mounted(VStack { Owner(probe: probe) })
        view.tap()
        #expect(view.texts == ["own 1 0"])
        probe.redraw?()
        #expect(view.texts == ["own 1 1"])
        view.tap()
        #expect(view.texts == ["own 2 1"])
        #expect(probe.created == 1)
    }
}
#endif
