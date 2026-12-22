import AtomicGraph
import Testing
@_spi(Host) @testable import AtomicCore

/// The properties of a view are handed their storage before each body, wherever they are kept in it.
@MainActor @Suite("Places of dynamic properties") struct DynamicPropertyPlacesTests {
    private struct Counter: DynamicProperty {
        var name = "counter"
        @State var count = 0
    }

    private struct Mixed: View {
        let title: String
        let action: () -> Void = {}
        weak var object: GraphHost?
        var inner = Counter()
        var maybe: Counter? = Counter(count: 10)
        var none: Counter?
        var pair = (1, Counter(count: 20))
        let content = Text("not looked into")
        @State var last = 30
        let seen: (Mixed) -> Void

        var body: some View {
            seen(self)
            return Text("\(title) \(inner.count) \(maybe?.count ?? -1) \(pair.1.count) \(last)")
        }

        var counts: [Int] { [inner.count, maybe?.count ?? -1, none?.count ?? -1, pair.1.count, last] }
    }

    @Test func eachPropertyKeepsItsOwnStorage() throws {
        var bodies: [Mixed] = []
        let host = GraphHost()
        var input: Attribute<Mixed>?
        func view(_ title: String) -> Mixed { Mixed(title: title, object: host, seen: { bodies.append($0) }) }
        host.onInstantiateOutputs = { h in
            _ = h.makeRootView(view("a")) { value, inputs in
                input = value.value
                return Mixed._makeView(view: value, inputs: inputs)
            }
        }
        host.instantiateIfNeeded()
        host.render(at: Time(seconds: 0)) { _ in }
        #expect(bodies.last?.counts == [0, 10, -1, 20, 30])
        let first = try #require(bodies.last)
        first.inner.count = 1
        first.maybe?.count = 11
        first.pair.1.count = 21
        first.last = 31
        host.render(at: Time(seconds: 1)) { _ in }
        #expect(bodies.last?.counts == [1, 11, -1, 21, 31])
        // A new value of the view has storage of its own until it is handed that of the place.
        input?.value = view("b")
        host.render(at: Time(seconds: 2)) { _ in }
        #expect(bodies.last?.title == "b")
        #expect(bodies.last?.counts == [1, 11, -1, 21, 31])
    }
}
