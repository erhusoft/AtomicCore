import Testing
import Foundation
@testable import AtomicCore

private final class CounterModel: @unchecked Sendable {
    var count: Int = 0
}

@Suite("ObservedObjectAndPhasesTests")
struct ObservedObjectAndPhasesTests {
    @Test
    func testObservedObject() {
        let model = CounterModel()
        var observed = ObservedObject(wrappedValue: model)
        #expect(observed.wrappedValue.count == 0)

        observed.wrappedValue.count = 5
        #expect(model.count == 5)
    }

    @Test
    func testOpacityTransitionAndOpenURL() {
        let opacity = OpacityTransition()
        #expect(opacity == OpacityTransition())

        var env = EnvironmentValues()
        let result = env.openURL(URL(string: "https://apple.com")!)
        switch result {
        case .systemAction:
            #expect(true)
        default:
            Issue.record("Expected systemAction")
        }
    }

    @Test
    func testPeriodicTimelineScheduleAndConcentricRectangle() {
        let now = Date()
        let periodic = PeriodicTimelineSchedule(from: now, by: 2.0)
        let entries = Array(periodic.entries(from: now).prefix(3))
        #expect(entries == [now, now.addingTimeInterval(2), now.addingTimeInterval(4)])

        let concentric = ConcentricRectangle(inset: 10)
        let rect = LayoutRect(origin: .zero, size: LayoutSize(width: 100, height: 100))
        let path = concentric.path(in: rect)
        #expect(!path.isEmpty)
    }

    @Test
    func testPhaseAnimator() {
        let animator = PhaseAnimator([0, 1, 2]) { phase in
            Text("Phase \(phase)")
        }
        let _ = animator
    }
}
