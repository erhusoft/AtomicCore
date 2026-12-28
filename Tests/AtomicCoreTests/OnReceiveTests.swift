#if canImport(Combine)
import Combine
import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private final class Probe {
    var received: [Int] = []
}

private struct Listener: View {
    let subject: PassthroughSubject<Int, Never>
    let probe: Probe
    @State private var last = 0

    var body: some View {
        Text("last \(last)")
            .onReceive(subject) { value in
                probe.received.append(value)
                last = value
            }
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
}

/// Keeps the digits of its text by listening to the text itself, as an app does with `text.publisher.collect()`.
private struct DigitsOnly: View {
    let probe: Probe
    @State var text = "30a4"

    var body: some View {
        Text(text)
            .onReceive(text.publisher.collect()) { characters in
                probe.received.append(characters.count)
                let digits = characters.filter(\.isNumber)
                if digits != characters { text = String(digits) }
            }
    }
}

@Suite(.serialized) @MainActor
 struct OnReceiveTests {
    @Test func theActionRunsForEachValueThePublisherSends() {
        let subject = PassthroughSubject<Int, Never>()
        let probe = Probe()
        let view = Mounted(Listener(subject: subject, probe: probe))
        subject.send(3)
        subject.send(7)
        #expect(probe.received == [3, 7])
        #expect(view.texts == ["last 7"])
    }

    @Test func aRedrawDoesNotSubscribeTwice() {
        let subject = PassthroughSubject<Int, Never>()
        let probe = Probe()
        let view = Mounted(Listener(subject: subject, probe: probe))
        subject.send(1)
        _ = view.texts
        _ = view.texts
        subject.send(2)
        #expect(probe.received == [1, 2])
    }

    @Test func anotherPublisherIsSubscribedAgain() {
        let probe = Probe()
        let view = Mounted(DigitsOnly(probe: probe))
        #expect(view.texts == ["304"])
        // Heard "30a4", then the "304" that it wrote, and no more: that one is the same publisher.
        #expect(probe.received == [4, 3])
        _ = view.texts
        #expect(probe.received == [4, 3])
    }

    @Test func siblingSynchronousPublishersDeliverInReverseCreationOrderOutsideGraphUpdate() {
        final class OrderLog {
            var events: [String] = []
        }
        struct Pair: View {
            let log: OrderLog
            var body: some View {
                VStack {
                    Text("first")
                        .onReceive(Just("first")) { value in
                            log.events.append("\(value):\(Graph.isUpdating)")
                        }
                    Text("second")
                        .onReceive(Just("second")) { value in
                            log.events.append("\(value):\(Graph.isUpdating)")
                        }
                }
            }
        }
        let log = OrderLog()
        _ = Mounted(Pair(log: log))
        // Matches SwiftUI macOS 15.8.3 [O: AtomicUI/Probes, `restaurant-app`, native/restaurant-app.txt:3].
        #expect(log.events == ["second:false", "first:false"])
    }
}
#endif
