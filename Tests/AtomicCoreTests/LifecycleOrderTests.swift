import Observation
import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Log: @unchecked Sendable {
    var events: [String] = []
    var text: String { events.joined(separator: " ") }
}

private final class Probe {
    var act: [() -> Void] = []
}

extension View {
    /// Notes that the view appears, that it goes away and that `value` changes.
    fileprivate func noted(_ name: String, _ log: Log, _ value: Int) -> some View {
        onAppear { log.events.append("+" + name) }
            .onDisappear { log.events.append("-" + name) }
            .onChange(of: value) { log.events.append(name) }
    }
}

private struct Counting<Content: View>: View {
    @State var value = 0
    let probe: Probe
    let content: (Int) -> Content

    var body: some View {
        probe.act = [{ value += 1 }]
        return content(value)
    }
}

/// A view that sets two states, or one of them twice, in one action.
private struct Two: View {
    @State var a = 0
    @State var b = 0
    let probe: Probe
    let log: Log
    let write: (Binding<Int>, Binding<Int>) -> Void

    var body: some View {
        log.events.append("body \(a) \(b)")
        probe.act = [{ write($a, $b); log.events.append("read \(a) \(b)") }]
        return Color.red
            .onChange(of: a) { log.events.append("a \($0)>\($1)") }
            .onChange(of: b) { log.events.append("b \($0)>\($1)") }
    }
}

@Observable private final class Model {
    var value = 0
}

private struct Observing: View {
    let model: Model
    let log: Log

    var body: some View {
        log.events.append("body \(model.value)")
        return Color.red.onChange(of: model.value) { log.events.append("\($0)>\($1)") }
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
        for _ in 0..<8 {
            frame += 0.1
            host.render(at: Time(seconds: frame)) { _ in }
            guard host.processLifecycle() else { return }
        }
    }
}

/// The order in which the views hear of their life is the one SwiftUI has in macOS 15.8.3.
@Suite(.serialized) @MainActor struct LifecycleOrderTests {
    private let red = Color.red

    /// What a view hears when it is shown, after each of two changes, and when it is let go.
    private func order<V: View>(@ViewBuilder _ content: @escaping (Log, Int) -> V) -> String {
        let log = Log()
        let probe = Probe()
        let view = Mounted(Counting(probe: probe) { content(log, $0) })
        for _ in 0..<2 {
            log.events.append("|")
            probe.act.forEach { $0() }
            view.render()
        }
        log.events.append("|")
        view.host.endLifecycle()
        return log.text
    }

    @Test func whatLeavesWithTheIdentityTransitionGoesBeforeTheOtherComes() {
        #expect(order { l, v in red.noted("a\(v)", l, 0).transition(.identity).id(v) } == "+a0 | -a0 +a1 | -a1 +a2 | -a2")
        #expect(order { l, v in red.noted("a\(v)", l, 0).transition(.opacity).id(v) } == "+a0 | +a1 -a0 | +a2 -a1 | -a2")
        #expect(order { l, v in red.noted("a\(v)", l, 0).id(v).transition(.identity) } == "+a0 | +a1 -a0 | +a2 -a1 | -a2")
        #expect(order { l, v in VStack { red; red.noted("a\(v)", l, 0).transition(.identity).id(v) } }
            == "+a0 | -a0 +a1 | -a1 +a2 | -a2")
        #expect(order { l, v in
            if v.isMultiple(of: 2) { red.noted("a", l, 0).transition(.identity) } else { red.noted("b", l, 0).transition(.identity) }
        } == "+a | -a +b | -b +a | -a")
    }

    @Test func aContainerIsToldBeforeItsElementsThatItAppearsAndAfterThemThatSomethingChanges() {
        #expect(order { l, v in VStack { red.noted("a", l, v); red.noted("b", l, v) }.noted("p", l, v) }
            == "+p +b +a | b a p | b a p | -p -b -a")
        #expect(order { l, v in
            VStack { VStack { red.noted("a", l, v); red.noted("b", l, v) }.noted("p", l, v); red.noted("c", l, v) }.noted("q", l, v)
        } == "+q +c +b +a +p | b a c p q | b a c p q | -q -c -b -a -p")
        #expect(order { l, v in
            VStack { HStack { ZStack { red.noted("a", l, v) }.noted("p", l, v) }.noted("q", l, v) }.noted("r", l, v)
        } == "+r +a +p +q | a p q r | a p q r | -r -a -p -q")
    }

    @Test func aViewInsideAnotherIsToldFirst() {
        #expect(order { l, v in red.noted("a", l, v).padding().noted("p", l, v).frame(width: 30).noted("q", l, v) }
            == "+a +p +q | a p q | a p q | -a -p -q")
        #expect(order { l, v in red.noted("a", l, v).background(red.noted("b", l, v)).noted("p", l, v) }
            == "+b +a +p | b a p | b a p | -b -a -p")
        #expect(order { l, v in
            red.noted("a", l, v).overlay { VStack { red.noted("b", l, v); red.noted("c", l, v) }.noted("d", l, v) }.noted("p", l, v)
        } == "+d +a +p +c +b | c b d a p | c b d a p | -d -a -p -c -b")
        #expect(order { l, v in
            VStack { red.noted("a", l, v).mask { VStack { red.noted("m", l, v) }.noted("n", l, v) }.noted("b", l, v) }.noted("p", l, v)
        } == "+n +p +m +a +b | m n a b p | m n a b p | -n -p -m -a -b")
    }

    @Test func elementsAreInTheOrderTheyAreWrittenHoweverDeepInBranches() {
        #expect(order { l, v in
            VStack {
                red.noted("x", l, v)
                if v < 9 {
                    red.noted("a", l, v)
                    if v < 9 {
                        red.noted("b", l, v)
                        VStack { red.noted("e", l, v) }.noted("c", l, v)
                    }
                    red.noted("d", l, v)
                }
                red.noted("y", l, v)
            }.noted("p", l, v)
        } == "+p +y +d +e +c +b +a +x | y x p e d a c b | y x p e d a c b | -p -y -d -e -c -b -a -x")
        #expect(order { l, v in
            VStack { red.noted("x", l, v); ForEach(0..<3, id: \.self) { red.noted("\($0)", l, v) }; red.noted("y", l, v) }.noted("p", l, v)
        } == "+p +y +2 +1 +0 +x | y x p 2 1 0 | y x p 2 1 0 | -p -y -2 -1 -0 -x")
        #expect(order { l, v in
            VStack { AnyView(VStack { red.noted("a", l, v) }.noted("p", l, v)).noted("r", l, v); red.noted("c", l, v) }.noted("q", l, v)
        } == "+q +c +a +p +r | c r q a p | c r q a p | -q -c -a -p -r")
    }

    @Test func whatIsNewAppearsBeforeWhatWasThereGoesAway() {
        #expect(order { l, v in HStack { red.noted("a", l, v); red.noted("b", l, v).id(v); red.noted("c", l, v) }.noted("p", l, v) }
            .hasPrefix("+p +c +b +a | c a p +b -b | c a p +b -b |"))
        #expect(order { l, v in Group { if v == 1 { red.noted("a", l, v) } else { red.noted("b", l, v) } } }
            == "+b | +a -b | +b -a | -b")
        // What an AnyView was goes first.
        #expect(order { l, v in v == 1 ? AnyView(red.noted("a", l, v)) : AnyView(Text("x").noted("b", l, v)) }
            == "+b | -b +a | -a +b | -b")
    }

    @Test func aViewAroundSeveralElementsIsThereWhileAnyIs() {
        #expect(order { l, v in
            VStack { Group { if v == 1 { red.noted("a", l, v) } }.noted("g", l, v); red.noted("b", l, v) }.noted("p", l, v)
        } == "+p +b | b g p +a +g | b g p -a -g | -p -b")
        #expect(order { l, v in
            VStack { ForEach(0..<(3 - v), id: \.self) { red.noted("\($0)", l, v) }.noted("g", l, v) }.noted("p", l, v)
        } == "+p +2 +g +1 +0 | g p 1 0 -2 | g p 0 -1 | -p -0 -g")
        #expect(order { l, v in VStack { EmptyView().noted("e", l, v); Text("").noted("t", l, v) } } == "+t | t e | t e | -t")
    }

    @Test func aViewWithoutSizeAppearsToo() {
        #expect(order { l, v in VStack { red.frame(width: 0, height: 0).noted("a", l, v); red.noted("b", l, v) } }
            == "+b +a | b a | b a | -b -a")
    }

    @Test func gridRowCellsShareTheEnclosingGridLifecycleContainer() {
        #expect(order { l, v in
            Grid { GridRow { red.noted("a", l, v); red.noted("b", l, v) }.noted("p", l, v) }.noted("q", l, v)
        } == "+q +b +p +a | b a p q | b a p q | -q -b -a -p")
        #expect(order { l, v in
            Grid {
                GridRow { red.noted("a", l, v); red.noted("b", l, v) }.noted("r1", l, v)
                GridRow { red.noted("c", l, v); red.noted("d", l, v) }.noted("r2", l, v)
            }.noted("q", l, v)
        } == "+q +d +r2 +c +b +r1 +a | d c r2 b a r1 q | d c r2 b a r1 q | -q -d -c -r2 -b -a -r1")
    }

    @Test func initialVisibleLazyRowsAppearTogetherBeforeDisappearingInOrder() {
        #expect(order { l, v in
            LazyVStack {
                if v == 0 {
                    ForEach(0..<3, id: \.self) { row in
                        red.frame(height: 10)
                            .onAppear { l.events.append("+\(row)") }
                            .onDisappear { l.events.append("-\(row)") }
                    }
                }
            }
            .modifier(_ScrollModifier(axes: .vertical, showsIndicators: false, offset: .zero, onScroll: { _ in }))
            .onAppear { l.events.append("+s") }
            .frame(width: 100, height: 100)
        } == "+s +2 +1 +0 | -0 -1 -2 | |")
    }

    // MARK: State

    private func log(writing write: @escaping (Binding<Int>, Binding<Int>) -> Void) -> String {
        let log = Log()
        let probe = Probe()
        let view = Mounted(Two(probe: probe, log: log, write: write))
        log.events = []
        probe.act.forEach { $0() }
        view.render()
        return log.events.joined(separator: ", ")
    }

    @Test func eachTransactionGoesFromWhatTheOneBeforeLeft() {
        #expect(log { a, _ in a.wrappedValue = 1; withAnimation { a.wrappedValue = 2 } }
            == "read 2 0, body 1 0, body 2 0, a 0>1, a 1>2")
        #expect(log { a, b in a.wrappedValue = 1; withAnimation { b.wrappedValue = 1 }; a.wrappedValue = 2 }
            == "read 2 1, body 1 0, body 1 1, body 2 1, a 0>1, b 0>1, a 1>2")
        #expect(log { a, _ in withAnimation { a.wrappedValue = 1 }; a.wrappedValue = 0 }
            == "read 0 0, body 1 0, body 0 0, a 0>1, a 1>0")
        #expect(log { a, _ in a.wrappedValue = 1; withAnimation(nil) { a.wrappedValue = 2 } }
            == "read 2 0, body 1 0, body 2 0, a 0>1, a 1>2")
    }

    @Test func changesInTheSameTransactionAreTakenInAtOnce() {
        #expect(log { a, _ in a.wrappedValue = 1; a.wrappedValue = 2 } == "read 2 0, body 2 0, a 0>2")
        #expect(log { a, b in withAnimation { a.wrappedValue = 1 }; withAnimation { a.wrappedValue = 2 } }
            == "read 2 0, body 2 0, a 0>2")
        #expect(log { a, _ in a.wrappedValue = 1; a.wrappedValue = 0 } == "read 0 0, body 0 0")
    }

    @Test func anObjectChangedInAnotherTransactionIsSeenAsItWas() {
        let log = Log()
        let model = Model()
        let view = Mounted(Observing(model: model, log: log))
        log.events = []
        model.value = 1
        withAnimation { model.value = 2 }
        view.render()
        #expect(log.events == ["body 1", "0>1", "body 2", "1>2"])
    }

    @Test func aCompletionRunsOnceHoweverManyChangesThereAre() {
        let log = Log()
        let probe = Probe()
        let view = Mounted(Two(probe: probe, log: log) { a, b in
            withAnimation(.linear(duration: 1)) { a.wrappedValue = 1; b.wrappedValue = 1 } completion: { log.events.append("done") }
        })
        log.events = []
        probe.act.forEach { $0() }
        view.render()
        var animator = DisplayListAnimator()
        _ = animator.items(for: [], transaction: view.host.takeChangeTransaction(), at: 0)
        #expect(log.events.filter { $0 == "done" }.count == 1)
    }

    @Test func synchronousOnChangeFromOnAppearRunsBeforeDeferredOnDisappear() {
        final class TabModel: ObservableObject {
            @Published var tab = 0
            @Published var connected = false
        }

        struct SwitchingTabs: View {
            @ObservedObject var model: TabModel
            let log: Log

            var body: some View {
                VStack {
                    if model.tab == 0 {
                        Color.red
                            .onAppear { log.events.append("+B") }
                            .onDisappear { log.events.append("-B") }
                    } else {
                        VStack {
                            Color.blue.onAppear { log.events.append("+childA") }
                        }
                        .onAppear {
                            log.events.append("+A")
                            model.connected = true
                        }
                        .onChange(of: model.connected) { _, value in
                            log.events.append("connected=\(value)")
                        }
                    }
                }
            }
        }

        let log = Log()
        let model = TabModel()
        let view = Mounted(SwitchingTabs(model: model, log: log))
        log.events = []
        model.tab = 1
        view.render()
        #expect(log.events == ["+childA", "+A", "connected=true", "-B"])
    }
}
