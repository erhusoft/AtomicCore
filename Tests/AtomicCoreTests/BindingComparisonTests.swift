import AtomicGraph
import Testing
@_spi(Host) @testable import AtomicCore

/// Each run of a body makes its bindings anew: those to the same place have to count as the same, or everything that
/// takes one is made again.
@MainActor @Suite("Binding comparison") struct BindingComparisonTests {
    private struct Point: Equatable { var x = 1, y = 2 }
    private final class Model { var name = "a"; var title = "a"; var point = Point() }

    @Test func bindingsToTheSamePropertyAreTheSame() {
        let model = Model()
        #expect(haveSameContent(Bindable(model).name, Bindable(model).name))
        #expect(!haveSameContent(Bindable(model).name, Bindable(model).title))
        #expect(!haveSameContent(Bindable(model).name, Bindable(Model()).name))
    }

    @Test func bindingsToAPartAreComparedByTheWholeAndThePart() {
        let model = Model()
        #expect(haveSameContent(Bindable(model).point.x, Bindable(model).point.x))
        #expect(!haveSameContent(Bindable(model).point.x, Bindable(model).point.y))
        #expect(!haveSameContent(Bindable(model).point.x, Bindable(Model()).point.x))
    }

    @Test func bindingsReadAndWriteWhatTheyReferTo() {
        let model = Model()
        Bindable(model).name.wrappedValue = "b"
        Bindable(model).point.y.wrappedValue = 9
        #expect(model.name == "b")
        #expect(model.point == Point(x: 1, y: 9))
        #expect(Bindable(model).point.y.wrappedValue == 9)
    }

    @Test func statesInTheViewTreeAreToldApart() throws {
        struct Two: View {
            @State var first = 1
            @State var second = 1
            let seen: (Binding<Int>, Binding<Int>) -> Void
            var body: some View {
                seen($first, $second)
                return Text("\(first) \(second)")
            }
        }
        var bindings: [(Binding<Int>, Binding<Int>)] = []
        let host = GraphHost()
        host.onInstantiateOutputs = { h in
            _ = h.makeRootView(Two { bindings.append(($0, $1)) }) { Two._makeView(view: $0, inputs: $1) }
        }
        host.instantiateIfNeeded()
        host.render(at: Time(seconds: 0)) { _ in }
        let (first, second) = try #require(bindings.last)
        #expect(!haveSameContent(first, second))
        first.wrappedValue = 5
        host.render(at: Time(seconds: 0)) { _ in }
        #expect(bindings.count > 1)
        // A state binding carries the value snapshot from when it was made: unchanged `second` stays equal while
        // `first` (now 5 instead of 1) compares as changed [O: AtomicUI/Probes, `changes`].
        let latest = try #require(bindings.last)
        #expect(!haveSameContent(first, latest.0))
        #expect(haveSameContent(second, latest.1))
        #expect(first.wrappedValue == 5)
        #expect(second.wrappedValue == 1)
    }
}
