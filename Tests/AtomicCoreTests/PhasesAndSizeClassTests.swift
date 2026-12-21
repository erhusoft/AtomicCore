import Testing
@testable import AtomicCore

@Suite("PhasesAndSizeClassTests")
@MainActor
struct PhasesAndSizeClassTests {
    @Test
    func testVisibilityAndShapeRole() {
        #expect(Visibility.allCases.count == 3)
        #expect(Visibility.allCases.contains(.visible))
        #expect(Visibility.allCases.contains(.hidden))
        #expect(Visibility.allCases.contains(.automatic))

        #expect(ShapeRole.allCases.count == 3)
        #expect(ShapeRole.allCases.contains(.fill))
        #expect(ShapeRole.allCases.contains(.stroke))
        #expect(ShapeRole.allCases.contains(.separator))
    }

    @Test
    func testUserInterfaceSizeClassEnvironment() {
        var env = EnvironmentValues()
        #expect(env.horizontalSizeClass == .regular)
        #expect(env.verticalSizeClass == .regular)

        env.horizontalSizeClass = .compact
        env.verticalSizeClass = .compact
        #expect(env.horizontalSizeClass == .compact)
        #expect(env.verticalSizeClass == .compact)
    }

    @Test
    func testVerticalDirectionAndTimelineScheduleMode() {
        #expect(VerticalDirection.allCases.count == 2)
        #expect(VerticalDirection.allCases.contains(.up))
        #expect(VerticalDirection.allCases.contains(.down))

        #expect(TimelineScheduleMode.allCases.count == 2)
    }

    @Test
    func testTransitionPhase() {
        #expect(TransitionPhase.identity.isIdentity)
        #expect(!TransitionPhase.willAppear.isIdentity)
        #expect(TransitionPhase.willAppear.value == -1.0)
        #expect(TransitionPhase.identity.value == 0.0)
        #expect(TransitionPhase.didDisappear.value == 1.0)
    }

    @Test
    func testScrollPhase() {
        #expect(!ScrollPhase.idle.isScrolling)
        #expect(ScrollPhase.interacting.isScrolling)
        #expect(ScrollPhase.decelerating.isScrolling)
        #expect(ScrollPhase.animating.isScrolling)
    }
}
