import Testing
import Foundation
@testable import AtomicCore

private struct AnimationStateModel: Animatable {
    var scale: Double
    var opacity: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(first: scale, second: opacity) }
        set {
            scale = newValue.first
            opacity = newValue.second
        }
    }
}

@Suite("KeyframeAnimationsTests")
@MainActor
struct KeyframeAnimationsTests {
    @Test
    func testIdentityTransition() {
        let id1 = IdentityTransition()
        let id2 = IdentityTransition()
        #expect(id1 == id2)
    }

    @Test
    func testKeyframes() {
        let linear = LinearKeyframe(1.5, duration: 0.3)
        #expect(linear.toValue == 1.5)
        #expect(linear.duration == 0.3)

        let cubic = CubicKeyframe(2.0, duration: 0.5)
        #expect(cubic.toValue == 2.0)
        #expect(cubic.duration == 0.5)

        let spring = SpringKeyframe(0.8, duration: 0.4)
        #expect(spring.toValue == 0.8)
        #expect(spring.duration == 0.4)
    }

    @Test
    func testKeyframeTrackAndTimeline() {
        let initial = AnimationStateModel(scale: 1.0, opacity: 1.0)
        let timeline = KeyframeTimeline(initialValue: initial) {
            KeyframeTrack(\AnimationStateModel.scale) { LinearKeyframe(2.0, duration: 1.0) }
            KeyframeTrack(\AnimationStateModel.opacity) { LinearKeyframe(0.0, duration: 2.0) }
        }
        #expect(timeline.duration == 2.0)
        #expect(timeline.value(time: 0.5).scale == 1.5)
        #expect(timeline.value(time: 0.5).opacity == 0.75)
    }
}
