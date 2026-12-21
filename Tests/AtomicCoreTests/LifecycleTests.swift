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

    var items: [DisplayListItem] {
        outputs?[DisplayListOutputKey.self]?.value.items ?? []
    }

    var texts: [String] {
        items.compactMap {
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

private struct RemovalStatus: View {
    @State private var removals = 0
    let visible: Bool
    let log: Log

    var body: some View {
        VStack {
            if visible {
                Text("present").onDisappear {
                    removals += 1
                    log.events.append("removed")
                }
            }
            Text("removed \(removals)")
        }
    }
}

@Suite(.serialized) @MainActor
 struct LifecycleTests {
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

    @Test func hiddenContentKeepsItsSpaceButCannotBeClicked() {
        let log = Log()
        let view = Mounted(HStack(spacing: 0) {
            Color.red.frame(width: 40, height: 20).onTapGesture { log.events.append("hidden") }.hidden()
            Color.blue.frame(width: 40, height: 20).onTapGesture { log.events.append("visible") }
        })
        #expect(view.items.filter { if case .fillRect? = $0.content { true } else { false } }.map(\.frame.x) == [40])

        let first = LayoutPoint(x: 5, y: 5)
        view.host.send(.down(first, time: 1))
        view.host.send(.up(first, time: 1.1))
        #expect(log.events.isEmpty)

        let second = LayoutPoint(x: 45, y: 5)
        view.host.send(.down(second, time: 2))
        view.host.send(.up(second, time: 2.1))
        #expect(log.events == ["visible"])
    }

    @Test func onDisappearUpdatesTheRemainingViewOnlyOnce() {
        let log = Log()
        let probe = Probe()
        let view = Mounted(Changing(probe: probe) { value in
            RemovalStatus(visible: value == 0, log: log)
        })
        #expect(view.texts == ["present", "removed 0"])
        #expect(log.events.isEmpty)
        probe.set?(1)
        view.render()
        #expect(view.texts == ["removed 1"])
        probe.set?(2)
        view.render()
        #expect(view.texts == ["removed 1"])
        #expect(log.events == ["removed"])
    }

    @Test func onChangeInitiallyReceivesTheCurrentValueInBothArguments() {
        let log = Log()
        let probe = Probe()
        let view = Mounted(Changing(probe: probe) { value in
            Text("current \(value)")
                .onChange(of: value, initial: true) { old, new in
                    log.events.append("\(old)>\(new) while drawing \(value)")
                }
        })
        #expect(log.events == ["0>0 while drawing 0"])
        probe.set?(3)
        view.render()
        view.render()
        #expect(view.texts == ["current 3"])
        #expect(log.events == ["0>0 while drawing 0", "0>3 while drawing 3"])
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
                if value < 4 {
                    Text("t \(value)").task(id: value / 2) {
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
        #expect(view.texts == ["t 1"])
        probe.set?(2)
        view.render()
        await count(3)
        probe.set?(4)
        view.render()
        await count(4)
        #expect(log.events.sorted() == ["end 0", "end 2", "start 0", "start 2"])
    }
}
