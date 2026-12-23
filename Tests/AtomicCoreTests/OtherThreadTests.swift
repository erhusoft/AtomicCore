import Foundation
import Observation
import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

@Observable private final class Model: @unchecked Sendable {
    var value = 0
}

private final class Probe: @unchecked Sendable {
    var binding: Binding<Int>?
    var limit: () -> Int? = { nil }
    var seen: [String] = []
}

private struct Reading: View {
    @State var count = 0
    @Environment(\.lineLimit) var lines
    let model: Model
    let probe: Probe

    var body: some View {
        let _ = probe.binding = $count
        let _ = probe.limit = { lines }
        let _ = probe.seen.append("\(count) \(model.value)")
        Color.red
    }
}

/// The program may change what the views read from any thread, as in SwiftUI. It is taken in by the one that draws.
@Suite(.serialized) @MainActor struct OtherThreadTests {
    private let host = GraphHost(sharedGraph: Graph())
    private let model = Model()
    private let probe = Probe()

    private func mount() {
        let view = Reading(model: model, probe: probe).lineLimit(3)
        func show<V: View>(_ view: V) {
            host.onInstantiateOutputs = { h in _ = h.makeRootView(view) { V._makeView(view: $0, inputs: $1) } }
        }
        show(view)
        host.instantiateIfNeeded()
        draw()
    }

    private func draw() {
        host.render(at: Time(seconds: Double(probe.seen.count) + 1)) { _ in }
    }

    /// Runs `action` in another thread, and then what it left for this one.
    private func elsewhere<Result: Sendable>(_ action: @escaping @Sendable () -> Result) async -> Result {
        let result = await withCheckedContinuation { continuation in
            DispatchQueue.global().async { continuation.resume(returning: action()) }
        }
        await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        return result
    }

    /// Writes in another thread while this one waits, so that nothing is taken in yet.
    private func writeElsewhereNow(_ value: Int) {
        let (probe, done) = (probe, DispatchSemaphore(value: 0))
        DispatchQueue.global().async {
            probe.binding?.wrappedValue = value
            done.signal()
        }
        done.wait()
    }

    @Test func stateIsReadBackWhereItIsWrittenAndThenDrawn() async {
        mount()
        let probe = probe
        let read = await elsewhere {
            probe.binding?.wrappedValue += 1
            probe.binding?.wrappedValue += 1
            return probe.binding?.wrappedValue
        }
        #expect(read == 2)
        #expect(probe.binding?.wrappedValue == 2)
        draw()
        #expect(probe.seen == ["0 0", "2 0"])
    }

    @Test func whatIsWrittenHereLaterWins() async {
        mount()
        writeElsewhereNow(5)
        probe.binding?.wrappedValue = 6
        _ = await elsewhere {}
        draw()
        #expect(probe.seen == ["0 0", "6 0"])
    }

    @Test func manyThreadsMayWriteAtOnce() async {
        mount()
        let probe = probe
        let read = await elsewhere {
            DispatchQueue.concurrentPerform(iterations: 500) { probe.binding?.wrappedValue = $0 }
            probe.binding?.wrappedValue = 1000
            return probe.binding?.wrappedValue
        }
        #expect(read == 1000)
        draw()
        #expect(probe.seen.last == "1000 0")
    }

    @Test func theBodyFollowsAnObjectThatChangesElsewhere() async {
        mount()
        let model = model
        await elsewhere { model.value = 7 }
        draw()
        #expect(probe.seen == ["0 0", "0 7"])
    }

    @Test func theEnvironmentIsReadElsewhere() async {
        mount()
        let probe = probe
        #expect(await elsewhere { probe.limit() } == 3)
    }

    @Test func theAnimationOfAnotherThreadComesWithWhatItWrote() async {
        mount()
        let probe = probe
        await elsewhere { withAnimation(.linear(duration: 2)) { probe.binding?.wrappedValue = 4 } }
        draw()
        #expect(probe.seen.last == "4 0")
        #expect(_currentTransaction.animation == nil)
    }
}
