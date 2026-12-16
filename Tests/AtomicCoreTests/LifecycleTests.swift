import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Log: @unchecked Sendable {
    var events: [String] = []
}

private final class Probe {
    var set: ((Int) -> Void)?
}

private struct Changing<Content: View>: View {
    @State var value = 0
    let probe: Probe
    let content: (Int) -> Content

    var body: some View {
        probe.set = { value = $0 }
        return content(value)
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

    /// Renders and runs the lifecycle actions, as a hosting view does.
    func render() {
        for _ in 0..<8 {
            frame += 0.1
            host.render(at: Time(seconds: frame)) { _ in }
            guard host.processLifecycle() else { return }
        }
    }

    var texts: [String] {
        (outputs?[DisplayListOutputKey.self]?.value.items ?? []).compactMap {
            if case let .text(string, _, _, _, _, _, _, _, _) = $0.content { return string } else { return nil }
        }
    }
}

private struct Loading: View {
    @State var title = "empty"

    var body: some View {
        Text(title).onAppear { title = "loaded" }
    }
}

@Suite(.serialized) struct LifecycleTests {
    @Test func onAppearRunsOnceAndItsChangesAreDrawn() {
        let log = Log()
        let probe = Probe()
        let view = Mounted(Changing(probe: probe) { value in
            VStack { Text("\(value)").onAppear { log.events.append("appear") } }
        })
        probe.set?(1)
        view.render()
        probe.set?(2)
        view.render()
        #expect(log.events == ["appear"])
        #expect(Mounted(Loading()).texts == ["loaded"])
    }

    @Test func viewsAppearAndDisappearWithTheirBranch() {
        let log = Log()
        let probe = Probe()
        let view = Mounted(Changing(probe: probe) { value in
            VStack {
                if value == 0 {
                    Text("a").onAppear { log.events.append("a in") }.onDisappear { log.events.append("a out") }
                } else {
                    Text("b").onAppear { log.events.append("b in") }.onDisappear { log.events.append("b out") }
                }
            }
        })
        probe.set?(1)
        view.render()
        probe.set?(0)
        view.render()
        #expect(log.events == ["a in", "a out", "b in", "b out", "a in"])
    }

    @Test func eachRowAppearsAndDisappears() {
        let log = Log()
        let probe = Probe()
        let view = Mounted(Changing(probe: probe) { value in
            VStack {
                ForEach(value == 0 ? ["x", "y"] : ["y", "z"], id: \.self) { name in
                    Text(name).onAppear { log.events.append("\(name) in") }
                        .onDisappear { log.events.append("\(name) out") }
                }
            }
        })
        probe.set?(1)
        view.render()
        #expect(log.events.sorted() == ["x in", "x out", "y in", "z in"])
    }

    @Test func aHiddenViewStillAppears() {
        let log = Log()
        _ = Mounted(VStack { Text("a").onAppear { log.events.append("in") }.hidden() })
        #expect(log.events == ["in"])
    }

    @Test func onChangeRunsWhenTheValueChanges() {
        let log = Log()
        let probe = Probe()
        let view = Mounted(Changing(probe: probe) { value in
            Text("v")
                .onChange(of: value) { old, new in log.events.append("\(old)>\(new)") }
                .onChange(of: value / 10) { log.events.append("tens") }
                .onChange(of: value, initial: true) { new in log.events.append("now \(new)") }
        })
        #expect(log.events == ["now 0"])
        log.events = []
        probe.set?(3)
        view.render()
        view.render()
        probe.set?(12)
        view.render()
        #expect(log.events.sorted() == ["0>3", "3>12", "now 12", "now 3", "tens"])
    }

    @Test(.timeLimit(.minutes(1))) func aTaskStartsOnAppearRestartsOnANewIdAndIsCancelledOnDisappear() async {
        let log = Log()
        let probe = Probe()
        let view = Mounted(Changing(probe: probe) { value in
            VStack {
                if value < 2 {
                    Text("t").task(id: value) {
                        log.events.append("start \(value)")
                        while !Task.isCancelled { await Task.yield() }
                        log.events.append("end \(value)")
                    }
                }
            }
        })
        @MainActor func count(_ number: Int) async {
            while log.events.count < number { await Task.yield() }
        }
        await count(1)
        probe.set?(1)
        view.render()
        await count(3)
        probe.set?(2)
        view.render()
        await count(4)
        #expect(log.events.sorted() == ["end 0", "end 1", "start 0", "start 1"])
    }
}
