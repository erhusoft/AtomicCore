import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Count: @unchecked Sendable { var value = 0 }

private struct Measurer: PlatformTextMeasurer {
    func size(of text: Text, proposal: ProposedLayoutSize) -> LayoutSize { LayoutSize(width: 10, height: 10) }
}

private struct ProgramKey: EnvironmentKey { static let defaultValue = 0 }
private final class Object: Sendable {}
private final class Sizes: @unchecked Sendable { var all: [Double?] = [] }
private struct ObjectKey: EnvironmentKey { static let defaultValue: Object? = nil }

/// A canvas draws again when something it read changes, and only then.
@Suite(.serialized) @MainActor
struct CanvasRedrawTests {
    /// How many times a canvas draws when `change` is made to what is around it.
    private func redraws(after change: (inout EnvironmentValues) -> Void,
                         _ draw: @escaping @Sendable (inout GraphicsContext) -> Void = { _ in }) -> Int {
        let count = Count()
        let view = Canvas { context, _ in
            count.value += 1
            draw(&context)
        }
        let host = GraphHost(sharedGraph: Graph())
        host.onInstantiateOutputs = { h in
            _ = h.makeRootView(view) { value, inputs in Canvas<EmptyView>._makeView(view: value, inputs: inputs) }
        }
        host.data.environment.value.textMeasurer = Measurer()
        host.instantiateIfNeeded()
        host.render(at: Time(seconds: 0)) { _ in }
        #expect(count.value == 1)
        change(&host.data.environment.value)
        host.render(at: Time(seconds: 1)) { _ in }
        return count.value - 1
    }

    @Test func whatIsNotReadDoesNotDrawItAgain() {
        #expect(redraws { $0.controlActiveState = .inactive } == 0)
        #expect(redraws { $0.lineLimit = 3 } == 0)
        #expect(redraws(after: { $0[ProgramKey.self] = 1 }) { _ = $0.environment.lineLimit } == 0)
        #expect(redraws(after: { $0.foregroundStyle = AnyShapeStyle(.red) }) {
            $0.fill(Path(LayoutRect(x: 0, y: 0, width: 5, height: 5)), with: .color(Color(red: 0, green: 1, blue: 0)))
        } == 0)
        #expect(redraws(after: { $0.controlActiveState = .inactive }) { $0.draw(Text("Words"), at: .zero) } == 0)
    }

    @Test func whatIsReadDrawsItAgain() {
        #expect(redraws { $0.displayScale = 3 } == 1)
        #expect(redraws(after: { $0.lineLimit = 3 }) { _ = $0.environment.lineLimit } == 1)
        #expect(redraws(after: { $0[ProgramKey.self] = 1 }) { _ = $0.environment[ProgramKey.self] } == 1)
        #expect(redraws(after: { $0.foregroundStyle = AnyShapeStyle(.red) }) {
            $0.fill(Path(LayoutRect(x: 0, y: 0, width: 5, height: 5)), with: .foreground)
        } == 1)
        #expect(redraws(after: { $0.lineLimit = 3 }) { $0.draw(Text("Words"), at: .zero) } == 1)
    }

    /// It is drawn again, for something else, in the environment there is by then.
    @Test func whatIsReadLaterIsNotOld() {
        let count = Count(), read = Count()
        let view = Canvas { context, _ in
            count.value += 1
            if count.value > 1 { read.value = context.environment[ProgramKey.self] }
        }
        let host = GraphHost(sharedGraph: Graph())
        host.onInstantiateOutputs = { h in
            _ = h.makeRootView(view) { value, inputs in Canvas<EmptyView>._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        host.render(at: Time(seconds: 0)) { _ in }
        host.data.environment.value[ProgramKey.self] = 5
        host.render(at: Time(seconds: 1)) { _ in }
        #expect(count.value == 1)
        host.data.environment.value.displayScale = 3
        host.render(at: Time(seconds: 2)) { _ in }
        #expect(count.value == 2 && read.value == 5)
    }

    @Test func aCopyReadsWhatItWasGiven() {
        let tracker = PropertyListTracker()
        var values = EnvironmentValues()
        values[ProgramKey.self] = 1
        var copy = values.withTracker(tracker)
        #expect(copy[ProgramKey.self] == 1)
        copy[ProgramKey.self] = 2
        copy.lineLimit = 7
        #expect(copy[ProgramKey.self] == 2 && copy.lineLimit == 7)
        // Only what was read of the one around counts.
        #expect(!tracker.hasDifferentUsedValues(values.propertyList))
        values.lineLimit = 3
        #expect(!tracker.hasDifferentUsedValues(values.propertyList))
        values[ProgramKey.self] = 3
        #expect(tracker.hasDifferentUsedValues(values.propertyList))
    }

    @Test func valuesThatAreNotEquatableAreCompared() {
        let one: any PlatformTextMeasurer = Measurer(), other: any PlatformTextMeasurer = Measurer()
        #expect(isSameTool(one, other))
        #expect(!isSameTool(one, DefaultTextMeasurer()))
        let object = Object()
        #expect(ObjectKey._valuesEqual(object, object))
        #expect(!ObjectKey._valuesEqual(object, Object()))
        #expect(ObjectKey._valuesEqual(nil, nil))
        #expect(!ObjectKey._valuesEqual(object, nil))
    }

    /// The sizes of the symbols a canvas finds with the tags 1, 2 and 3.
    private func found<Symbols: View>(@ViewBuilder _ symbols: () -> Symbols) -> [Double?] {
        let sizes = Sizes()
        let view = Canvas { context, _ in
            sizes.all = [1, 2, 3].map { context.resolveSymbol(id: $0).map { Double($0.size.width) } }
        } symbols: { symbols() }
        let host = GraphHost(sharedGraph: Graph())
        host.onInstantiateOutputs = { h in
            _ = h.makeRootView(view) { value, inputs in Canvas<Symbols>._makeView(view: value, inputs: inputs) }
        }
        host.instantiateIfNeeded()
        host.render(at: Time(seconds: 0)) { _ in }
        return sizes.all
    }

    @Test func symbolsAreFoundHoweverManyThereAre() {
        func square(_ side: Double) -> some View { Color(red: 1, green: 0, blue: 0).frame(width: side, height: side) }
        #expect(found { square(10).tag(1) } == [10, nil, nil])
        #expect(found { square(10).tag(1); square(20).tag(2) } == [10, 20, nil])
        #expect(found { square(10) } == [nil, nil, nil])
        #expect(found { if false { square(10).tag(1) } } == [nil, nil, nil])
        #expect(found { ForEach(1..<3) { square(Double($0 * 10)).tag($0) }; square(40).tag(3) } == [10, 20, 40])
    }

    @Test func theRowsOfAForEachAreFoundByTheirIdentity() {
        func square(_ side: Double) -> some View { Color(red: 1, green: 0, blue: 0).frame(width: side, height: side) }
        // Over a range, by their place.
        #expect(found { ForEach(2..<5) { square(Double($0 * 10)) } } == [30, 40, nil])
        #expect(found { ForEach([3, 1, 2], id: \.self) { square(Double($0 * 10)) } } == [10, 20, 30])
        #expect(found { HStack { ForEach(1..<3) { square(Double($0 * 10)) } } } == [nil, nil, nil])
    }
}
