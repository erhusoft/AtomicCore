import Testing
import Foundation
import AtomicGraph
@_spi(Host) @testable import AtomicCore

private struct Values: Equatable {
    var scale = 1.0
    var offset = 0.0
}

@Suite @MainActor
 struct KeyframeTimelineTests {
    private func close(_ a: Double, _ b: Double, _ tolerance: Double = 1e-9) -> Bool { abs(a - b) <= tolerance }

    @Test func linearKeyframesFollowEachOther() {
        let timeline = KeyframeTimeline(initialValue: 0.0) {
            LinearKeyframe(10.0, duration: 1)
            LinearKeyframe(0.0, duration: 2)
        }
        #expect(timeline.duration == 3)
        #expect(close(timeline.value(time: 0), 0))
        #expect(close(timeline.value(time: 0.5), 5))
        #expect(close(timeline.value(time: 1), 10))
        #expect(close(timeline.value(time: 2), 5))
        #expect(close(timeline.value(time: 9), 0))
        #expect(close(timeline.value(progress: 0.5), 7.5))
    }

    @Test func aLinearKeyframeFollowsItsTimingCurve() {
        let timeline = KeyframeTimeline(initialValue: 0.0) {
            LinearKeyframe(1.0, duration: 1, timingCurve: .easeIn)
        }
        #expect(close(timeline.value(time: 0.5), UnitCurve.easeIn.value(at: 0.5)))
    }

    @Test func aMoveKeyframeJumps() {
        let timeline = KeyframeTimeline(initialValue: 0.0) {
            LinearKeyframe(4.0, duration: 1)
            MoveKeyframe(10.0)
            LinearKeyframe(20.0, duration: 1)
        }
        #expect(timeline.duration == 2)
        #expect(close(timeline.value(time: 0.999_999), 4, 1e-4))
        #expect(close(timeline.value(time: 1), 10))
        #expect(close(timeline.value(time: 1.5), 15))
    }

    @Test func cubicKeyframesPassThroughTheirValuesSmoothly() {
        let timeline = KeyframeTimeline(initialValue: 0.0) {
            CubicKeyframe(10.0, duration: 1)
            CubicKeyframe(0.0, duration: 1)
        }
        #expect(close(timeline.value(time: 1), 10))
        #expect(close(timeline.value(time: 2), 0))
        // The curve turns at the top instead of meeting it in a corner, so it is above a straight line just before.
        #expect(timeline.value(time: 0.9) > 9)
        // Flat at the top, and the same slope on both sides of a keyframe on the way up.
        #expect(close(timeline.value(time: 0.99), timeline.value(time: 1.01), 1e-9))
        let rising = KeyframeTimeline(initialValue: 0.0) {
            CubicKeyframe(5.0, duration: 1)
            CubicKeyframe(10.0, duration: 1)
        }
        let before = rising.value(time: 1) - rising.value(time: 0.99)
        let after = rising.value(time: 1.01) - rising.value(time: 1)
        #expect(close(before, after, 1e-3))
    }

    @Test func aSpringKeyframeSettlesOnItsValue() {
        let timeline = KeyframeTimeline(initialValue: 0.0) {
            SpringKeyframe(1.0, duration: 2, spring: .bouncy)
        }
        #expect(timeline.duration == 2)
        let spring = Spring.bouncy
        #expect(close(timeline.value(time: 0.2), spring.value(fromValue: 0, toValue: 1, initialVelocity: 0, time: 0.2)))
        #expect(close(timeline.value(time: 5), 1))
    }

    @Test func aSpringKeyframeWithoutADurationLastsUntilItSettles() {
        let timeline = KeyframeTimeline(initialValue: 0.0) { SpringKeyframe(1.0, spring: .smooth) }
        #expect(close(timeline.duration, Spring.smooth.settlingDuration()))
    }

    @Test func tracksMovePropertiesSideBySide() {
        let timeline = KeyframeTimeline(initialValue: Values()) {
            KeyframeTrack(\.scale) {
                LinearKeyframe(2.0, duration: 1)
            }
            KeyframeTrack(\.offset) {
                LinearKeyframe(100.0, duration: 2)
                LinearKeyframe(0.0, duration: 2)
            }
        }
        #expect(timeline.duration == 4)
        #expect(timeline.value(time: 0.5) == Values(scale: 1.5, offset: 25))
        #expect(timeline.value(time: 3) == Values(scale: 2, offset: 50))
    }

    @Test func keyframesCanBeChosenAndRepeated() {
        for wobble in [false, true] {
            let timeline = KeyframeTimeline(initialValue: 0.0) {
                if wobble {
                    for _ in 0..<3 { LinearKeyframe(1.0, duration: 1); LinearKeyframe(0.0, duration: 1) }
                } else {
                    MoveKeyframe(5.0)
                }
            }
            #expect(timeline.duration == (wobble ? 6 : 0))
        }
    }
}

private final class Probe {
    var set: ((Int) -> Void)?
}

private struct Triggered<Content: View>: View {
    @State var trigger = 0
    let probe: Probe
    let content: (Int) -> Content

    var body: some View {
        probe.set = { trigger = $0 }
        return content(trigger)
    }
}

/// Mounts a view and follows the texts it draws.
@MainActor private final class Watched {
    let host = GraphHost(sharedGraph: Graph())
    private var outputs: ViewOutputs?
    private var frame = 0.0
    private(set) var seen: [String] = []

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
            guard host.processLifecycle() else { break }
        }
        let text = (outputs?[DisplayListOutputKey.self]?.value.items ?? []).compactMap {
            if case let .text(string, _, _, _, _, _, _, _, _) = $0.content { return string } else { return nil }
        }.joined()
        if seen.last != text { seen.append(text) }
    }

    var current: String { seen.last ?? "" }

    /// Follows the view until `condition` holds. The keyframes play in real time and the main actor may be busy with
    /// other tests for seconds, so what is waited for is what is drawn, not a time.
    func watch(atMost seconds: Double = 40, until condition: (Watched) -> Bool) async {
        let end = Date().addingTimeInterval(seconds)
        while !condition(self), Date() < end {
            try? await Task.sleep(nanoseconds: 5_000_000)
            render()
        }
    }

    func watch(for seconds: Double) async {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            try? await Task.sleep(nanoseconds: 5_000_000)
            render()
        }
    }
}

@MainActor @Suite(.serialized) struct KeyframeAnimatorTests {
    @Test(.timeLimit(.minutes(1))) func repeatingKeyframesGoRoundAndRound() async {
        let view = Watched(KeyframeAnimator(initialValue: 0.0) { value in
            Text(value < 0.5 ? "low" : "high")
        } keyframes: { _ in
            MoveKeyframe(0.0)
            LinearKeyframe(1.0, duration: 0.05)
            LinearKeyframe(0.0, duration: 0.05)
        })
        await view.watch { $0.seen.count >= 6 }
        #expect(view.seen.count >= 6)
        #expect(Array(view.seen.prefix(4)) == ["low", "high", "low", "high"])
    }

    @Test(.timeLimit(.minutes(1))) func aTriggerRunsTheKeyframesOnceAndKeepsTheirLastValue() async {
        let probe = Probe()
        let view = Watched(Triggered(probe: probe) { trigger in
            KeyframeAnimator(initialValue: 0.0, trigger: trigger) { value in
                Text(String(format: "%.0f", value))
            } keyframes: { start in
                LinearKeyframe(start + 10, duration: 0.3)
            }
        })
        await view.watch(for: 0.15)
        #expect(view.seen == ["0"])
        probe.set?(1)
        await view.watch { $0.current == "10" }
        #expect(view.current == "10")
        #expect(view.seen.count > 2)
        // The next run starts where the last one ended.
        probe.set?(2)
        await view.watch { $0.current == "20" }
        #expect(view.current == "20")
    }

    @Test(.timeLimit(.minutes(1))) func theModifierHandsTheViewToItsContent() async {
        let probe = Probe()
        let view = Watched(Triggered(probe: probe) { trigger in
            Text("v").keyframeAnimator(initialValue: Values(), trigger: trigger) { content, values in
                HStack(spacing: 0) {
                    content
                    Text(values.offset > 0 ? "+" : "0")
                }
            } keyframes: { _ in
                KeyframeTrack(\.offset) { LinearKeyframe(5.0, duration: 0.05) }
            }
        })
        #expect(view.current == "v0")
        probe.set?(1)
        await view.watch { $0.current == "v+" }
        #expect(view.current == "v+")
    }
}
