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
    var actions: [() -> Void] = []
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

private final class Bodies {
    var names: [String] = []
    /// What was computed since it was last asked for.
    func taken() -> [String] {
        defer { names = [] }
        return names.sorted()
    }
}

private struct HasObserved: View {
    @ObservedObject var model: Model
    let bodies: Bodies
    var body: some View { let _ = bodies.names.append("observed"); Color.red }
}

private struct HasState: View {
    @StateObject var model: Counted
    let bodies: Bodies
    var body: some View { let _ = bodies.names.append("state"); Color.red }
}

private struct Remade: View {
    let probe: Probe
    let bodies: Bodies
    let model: Model
    @State var count = 0

    var body: some View {
        probe.redraw = { count += 1 }
        return VStack {
            Text("\(count)")
            HasObserved(model: model, bodies: bodies)
            HasState(model: Counted(probe), bodies: bodies)
        }
    }
}

private struct HasEnvironment: View {
    @EnvironmentObject var model: Model
    let bodies: Bodies
    var body: some View { let _ = bodies.names.append("environment"); Color.red }
}

private struct Nested: View {
    let number: Int
    let bodies: Bodies
    var body: some View { let _ = bodies.names.append(BodyInspection.changes(of: Self.self)); Color.red }
}

private struct Changing: View {
    @State var count = 0
    @State var onlyPassed = 0
    @State var limit: Int?
    @ObservedObject var model: Model
    let probe: Probe
    let bodies: Bodies

    struct Leaf: View {
        @Binding var passed: Int
        @Environment(\.lineLimit) var lines
        let bodies: Bodies
        var body: some View { let _ = bodies.names.append(BodyInspection.changes(of: Self.self)); Color.red }
    }

    var body: some View {
        let _ = bodies.names.append(BodyInspection.changes(of: Self.self))
        let _ = probe.actions = [{ count += 1 }, { onlyPassed += 1; count += 1 }, { limit = 2 }]
        VStack { Nested(number: count, bodies: bodies); Leaf(passed: $onlyPassed, bodies: bodies).lineLimit(limit) }
    }
}

@Suite(.serialized) @MainActor
 struct ObservableObjectTests {
    @Test func aBodyFollowsTheObjectsItHasEvenIfItDoesNotReadThem() {
        let (model, other, probe, bodies) = (Model(), Model(), Probe(), Bodies())
        let owned = Counted(probe)
        let view = Mounted(VStack {
            HasObserved(model: model, bodies: bodies)
            HasState(model: owned, bodies: bodies)
            HasEnvironment(bodies: bodies).environmentObject(model)
        })
        #expect(bodies.taken() == ["environment", "observed", "state"])
        model.count += 1
        _ = view.texts
        #expect(bodies.taken() == ["environment", "observed"])
        owned.value += 1
        other.count += 1
        _ = view.texts
        #expect(bodies.taken() == ["state"])
    }

    @Test func theObjectOfAStateIsMadeBeforeTheBodyThatDoesNotReadIt() {
        let (probe, bodies) = (Probe(), Bodies())
        let view = Mounted(HasState(model: Counted(probe), bodies: bodies))
        #expect(probe.created == 1)
        _ = view
    }

    /// A view with a state object is not the same when the view around makes it again, as in SwiftUI of macOS 15.8.3,
    /// while one that only observes the same object is [O: AtomicUI/Probes, `objects`].
    @Test func aViewWithAStateObjectRunsItsBodyWhenItIsMadeAgain() {
        let (probe, bodies) = (Probe(), Bodies())
        let model = Model()
        let view = Mounted(Remade(probe: probe, bodies: bodies, model: model))
        bodies.names = []
        probe.redraw?()
        _ = view.texts
        #expect(bodies.names.sorted() == ["state"])
        // The object it had is kept.
        #expect(probe.created == 1)
    }

    @Test func aBodySaysWhatChanged() {
        let (model, probe, bodies) = (Model(), Probe(), Bodies())
        let view = Mounted(Changing(model: model, probe: probe, bodies: bodies))
        #expect(bodies.taken() == [
            "Changing.Leaf: @self, @identity, _lines changed.",
            "Changing: @self, @identity, _count, _onlyPassed, _limit, _model changed.", "Nested: @self changed.",
        ])
        func changes(after action: () -> Void) -> [String] {
            action()
            _ = view.texts
            return bodies.taken()
        }
        #expect(changes { probe.actions[0]() } == ["Changing: _count changed.", "Nested: @self changed."])
        // Changing `onlyPassed` while the parent recomputes updates the `$onlyPassed` binding snapshot, so `Leaf`
        // sees `@self` change just as in SwiftUI [O: AtomicUI/Probes, `changes`].
        #expect(changes { probe.actions[1]() } == [
            "Changing.Leaf: @self changed.", "Changing: _count changed.", "Nested: @self changed.",
        ])
        #expect(changes { probe.actions[2]() } == ["Changing.Leaf: _lines changed.", "Changing: _limit changed."])
        #expect(changes { model.count += 1 } == ["Changing: _model changed."])
    }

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
