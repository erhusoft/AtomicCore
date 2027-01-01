import AtomicCombine
import Foundation
import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Notes: @unchecked Sendable {
    var all: [String] = []
    var set: ((Int) -> Void)?

    /// What has been noted since the last time.
    func taken() -> [String] {
        defer { all = [] }
        return all
    }
}

private struct Told: PreferenceKey {
    static let defaultValue = 0
    static func reduce(value: inout Int, nextValue: () -> Int) { value += nextValue() }
}

private struct Drawn: Shape {
    let notes: Notes
    let value: Int

    func path(in rect: LayoutRect) -> Path {
        notes.all.append("drawn \(value)")
        return Path(rect)
    }
}

private struct Changing<Content: View>: _RemoveGlobalActorIsolation, View {
    @State var value = 0
    let notes: Notes
    let content: (Int) -> Content

    var body: some View {
        notes.set = { value = $0 }
        return content(value)
    }
}

private final class Mounted {
    let host = GraphHost(sharedGraph: Graph())
    private var frame = 0.0

    init<V: View>(_ view: V) {
        host.onInstantiateOutputs = { h in _ = h.makeRootView(view) { V._makeView(view: $0, inputs: $1) } }
        host.instantiateIfNeeded()
        render()
    }

    @discardableResult func render() -> Int {
        defer { frame += 0.1 }
        return host.render(at: Time(seconds: frame)) { $0.readRootOutput(for: DisplayListOutputKey.self)?.items.count ?? 0 }
    }
}

/// What a window shows is drawn after everything else is worked out, as SwiftUI does it.
@Suite(.serialized) @MainActor struct UpdateOrderTests {
    @Test func whatIsToldAndHeardGoesBeforeTheDrawing() {
        let notes = Notes()
        let mounted = Mounted(Changing(notes: notes) { value in
            Drawn(notes: notes, value: value)
                .transformPreference(Told.self) { notes.all.append("told"); $0 = value }
                .onPreferenceChange(Told.self) { notes.all.append("heard \($0)") }
        })
        #expect(notes.taken() == ["told", "heard 0", "drawn 0"])
        for value in 1...2 {
            notes.set?(value)
            mounted.render()
            #expect(notes.taken() == ["told", "heard \(value)", "drawn \(value)"])
        }
    }

    /// Who hears of a change and makes another one has it drawn at once, and not what there was in between.
    @Test func whatIsHeardIsInTheSameDrawing() {
        let notes = Notes()
        let mounted = Mounted(Changing(notes: notes) { Heard(notes: notes, value: $0) })
        #expect(notes.taken() == ["drawn 0"])
        notes.set?(3)
        mounted.render()
        // The second one is heard because of the first.
        #expect(notes.taken() == ["drawn 113"] && !mounted.host.hasPendingTransactions)
        notes.set?(4)
        mounted.render()
        #expect(notes.taken() == ["drawn 114"])
    }

    /// Nor is it drawn before its time because another window animates what it hears.
    @Test func anotherWindowThatAnimatesDoesNotDrawThisOne() {
        let notes = Notes(), others = Notes()
        let other = Mounted(Changing(notes: others) { HeardAnimated(notes: others, value: $0) })
        // From the start it has changed an object, which was taken in.
        let mounted = Mounted(Changing(notes: notes) { HeardByObject(notes: notes, value: $0) })
        _ = notes.taken()
        for value in 1...2 {
            others.set?(value)
            notes.set?(value)
            other.render()
            #expect(notes.taken().isEmpty)
            mounted.render()
            #expect(notes.taken() == ["drawn \(value + 10 * value)"])
        }
    }

    /// What waits to be taken in is told of once, however many times an object changes.
    @Test func manyChangesOfAnObjectLeaveNothingBehind() throws {
        let notes = Notes()
        let mounted = Mounted(Changing(notes: notes) { HeardByObject(notes: notes, value: $0) })
        func waiting() throws -> Int {
            let count = GraphHost.objectWritesWaitingForTesting
            try #require(count > 0)
            return count
        }
        let first = try waiting()
        for value in 1...50 {
            notes.set?(value)
            mounted.render()
        }
        #expect(notes.all.last == "drawn 550")
        #expect(try waiting() <= first)
    }

    /// One that never settles is drawn all the same, and does not keep the program waiting.
    @Test func whatNeverSettlesIsDrawn() {
        let notes = Notes()
        let mounted = Mounted(Changing(notes: notes) { _ in Endless(notes: notes) })
        #expect(notes.taken().count == 1)
        mounted.render()
        #expect(notes.taken().count == 1)
    }

    /// The rows that are made as the rest is placed are told of in the same update.
    @Test func theRowsMadeInTheDrawingAreUpToDate() {
        let notes = Notes()
        let mounted = Mounted(Changing(notes: notes) { value in
            GeometryReader { _ in
                VStack {
                    ForEach(0...value, id: \.self) { row in
                        Drawn(notes: notes, value: row).preference(key: Told.self, value: 1)
                    }
                }
                .onPreferenceChange(Told.self) { notes.all.append("heard \($0)") }
            }
        })
        #expect(notes.taken().filter { $0.hasPrefix("heard") } == ["heard 1"] && !mounted.host.needsTransaction)
        notes.set?(2)
        #expect(mounted.render() == 3)
        #expect(notes.taken().filter { $0.hasPrefix("heard") } == ["heard 3"] && !mounted.host.needsTransaction)
        notes.set?(4)
        mounted.host.flushTransactions()
        mounted.host.updateOutputs(at: Time(seconds: 9))
        #expect(!mounted.host.needsTransaction)
    }

    /// A change of only the drawing has to be known before it is drawn, or nobody would ask for it.
    @Test func aChangeOfTheDrawingAloneIsPending() {
        let notes = Notes()
        let mounted = Mounted(Changing(notes: notes) { Drawn(notes: notes, value: $0) })
        #expect(notes.taken() == ["drawn 0"] && !mounted.host.needsTransaction)
        notes.set?(1)
        mounted.host.flushTransactions()
        #expect(mounted.host.needsTransaction && notes.taken().isEmpty)
        #expect(mounted.render() == 1)
        #expect(notes.taken() == ["drawn 1"] && !mounted.host.needsTransaction)

        // Also when it is brought up to date without a window that shows it.
        notes.set?(2)
        mounted.host.flushTransactions()
        mounted.host.updateOutputs(at: Time(seconds: 9))
        #expect(notes.taken() == ["drawn 2"] && !mounted.host.needsTransaction)
    }
}

private struct Heard: _RemoveGlobalActorIsolation, View {
    @State var first = 0
    @State var second = 0
    let notes: Notes
    let value: Int

    var body: some View {
        Drawn(notes: notes, value: value + first + second)
            .preference(key: Told.self, value: value)
            .onPreferenceChange(Told.self) { first = $0 == 0 ? 0 : 10 }
            .preference(key: ToldToo.self, value: first)
            .onPreferenceChange(ToldToo.self) { second = $0 * 10 }
    }
}

private struct HeardAnimated: _RemoveGlobalActorIsolation, View {
    @State var heard = 0
    let notes: Notes
    let value: Int

    var body: some View {
        Drawn(notes: notes, value: value + heard)
            .preference(key: Told.self, value: value)
            .onPreferenceChange(Told.self) { new in withAnimation(.linear(duration: 1)) { heard = new } }
    }
}

private final class HeardObject: ObservableObject {
    @Published var heard = 0
}

private struct HeardByObject: _RemoveGlobalActorIsolation, View {
    @StateObject var object = HeardObject()
    let notes: Notes
    let value: Int

    var body: some View {
        Drawn(notes: notes, value: value + object.heard)
            .preference(key: Told.self, value: value)
            .onPreferenceChange(Told.self) { object.heard = $0 * 10 }
    }
}

private struct ToldToo: PreferenceKey {
    static let defaultValue = 0
    static func reduce(value: inout Int, nextValue: () -> Int) { value += nextValue() }
}

private struct Endless: _RemoveGlobalActorIsolation, View {
    @State var count = 0
    let notes: Notes

    var body: some View {
        Drawn(notes: notes, value: count)
            .preference(key: Told.self, value: count)
            .onPreferenceChange(Told.self) { count = $0 + 1 }
    }
}
