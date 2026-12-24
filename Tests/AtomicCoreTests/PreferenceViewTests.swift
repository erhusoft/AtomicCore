import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private struct Sum: PreferenceKey {
    static let defaultValue = 0
    static func reduce(value: inout Int, nextValue: () -> Int) { value += nextValue() }
}

private final class Probe {
    var received: [Int] = []
    var set: ((Int) -> Void)?
}

private struct Driven<Content: View>: _RemoveGlobalActorIsolation, View {
    @State var number = 1
    let probe: Probe
    let content: (Int) -> Content

    var body: some View {
        probe.set = { number = $0 }
        return content(number).onPreferenceChange(Sum.self) { probe.received.append($0) }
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

    var itemCount: Int { outputs?[DisplayListOutputKey.self]?.value.items.count ?? 0 }
}

/// Mounts `content`, then changes the number to each of `numbers`, and returns what the action received.
private func received<Content: View>(
    changingTo numbers: [Int] = [],
    _ content: @escaping (Int) -> Content
) -> [Int] {
    let probe = Probe()
    let view = Mounted(Driven(probe: probe, content: content))
    for number in numbers {
        probe.set?(number)
        view.render()
    }
    return withExtendedLifetime(view) { probe.received }
}

@Suite(.serialized) @MainActor
 struct PreferenceViewTests {
    @Test func actionReceivesTheValueAndItsChanges() {
        #expect(received(changingTo: [2, 2, 5]) { Text("a").preference(key: Sum.self, value: $0) } == [1, 2, 5])
    }

    @Test func actionReceivesTheDefaultWhereAViewMayWrite() {
        #expect(received { _ in Text("a") } == [])
        #expect(received { _ in VStack { Text("a"); Text("b") } } == [])
        #expect(received { number in ForEach(0..<number, id: \.self) { Text("\($0)") } } == [0])
        #expect(received { _ in VStack { AnyView(Text("a")) } } == [0])
    }

    @Test func siblingsAreReduced() {
        let values = received(changingTo: [3]) { number in
            VStack {
                Text("a").preference(key: Sum.self, value: number)
                HStack {
                    Text("b").preference(key: Sum.self, value: 10)
                    Text("c").preference(key: Sum.self, value: 100)
                }
                ZStack { Color.red.background(Color.blue.preference(key: Sum.self, value: 1000)) }
            }
        }
        #expect(values == [1111, 1113])
    }

    @Test func theOuterWriterReplacesTheInnerOne() {
        let values = received { _ in Text("a").preference(key: Sum.self, value: 3).preference(key: Sum.self, value: 4) }
        #expect(values == [4])
    }

    @Test func transformChangesTheValueFromBelow() {
        let values = received { number in
            Text("a").preference(key: Sum.self, value: number).transformPreference(Sum.self) { $0 *= 7 }
        }
        #expect(values == [7])
    }

    @Test func rowsOfForEachContribute() {
        let values = received(changingTo: [4, 0]) { number in
            ForEach(0..<number, id: \.self) { Text("\($0)").preference(key: Sum.self, value: 1) }
        }
        #expect(values == [1, 4, 0])
    }

    @Test func conditionalBranchesContribute() {
        let values = received(changingTo: [2, 1]) { number in
            VStack {
                if number > 1 {
                    Text("big").preference(key: Sum.self, value: 50)
                } else {
                    Text("small")
                }
            }
        }
        #expect(values == [0, 50, 0])
    }

    @Test func aNestedActionIsCalledInsideAContainer() {
        let probe = Probe()
        let view = Mounted(VStack {
            Text("a").preference(key: Sum.self, value: 8).onPreferenceChange(Sum.self) { probe.received.append($0) }
            Text("b")
        })
        #expect(withExtendedLifetime(view) { probe.received } == [8])
    }

    @Test func preferenceModifiersKeepTheContent() {
        let view = Mounted(Text("a")
            .preference(key: Sum.self, value: 1)
            .transformPreference(Sum.self) { _ in }
            .onPreferenceChange(Sum.self) { _ in })
        #expect(view.itemCount == 1)
    }
}
