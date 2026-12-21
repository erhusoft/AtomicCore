import Testing
import Foundation
@testable import AtomicCore

@Suite("MaterialAndMatchedGeometryTests")
@MainActor
struct MaterialAndMatchedGeometryTests {
    @Test
    func testMaterialVariants() {
        let thin = Material.thinMaterial
        let regular = Material.regularMaterial
        let thick = Material.thickMaterial
        let ultraThin = Material.ultraThinMaterial
        let ultraThick = Material.ultraThickMaterial

        #expect(thin.thickness == .thin)
        #expect(regular.thickness == .regular)
        #expect(thick.thickness == .thick)
        #expect(ultraThin.thickness == .ultraThin)
        #expect(ultraThick.thickness == .ultraThick)
    }

    @Test
    func testMatchedGeometryPropertiesOptionSet() {
        let props: MatchedGeometryProperties = .frame
        #expect(props.contains(.position))
        #expect(props.contains(.size))

        let posOnly: MatchedGeometryProperties = .position
        #expect(!posOnly.contains(.size))
    }

    @Test
    func testAnimationStateAndCriteria() {
        let state = AnimationState(value: 10.0, velocity: 2.0)
        #expect(state.value == 10.0)
        #expect(state.velocity == 2.0)

        let crit1 = AnimationCompletionCriteria.logicallyComplete
        let _ = crit1
    }

    @Test
    func testKeyframesBuilder() {
        let timeline = KeyframeTimeline(initialValue: 0.0) {
            LinearKeyframe(1.0, duration: 0.2)
            LinearKeyframe(2.0, duration: 0.3)
        }
        #expect(abs(timeline.duration - 0.5) < 1e-12)
    }

    @Test
    func testMatchedGeometryModifier() {
        let ns = Namespace()
        let view = Text("Matched")
            .matchedGeometryEffect(id: "card", in: ns.wrappedValue)

        let _ = view
    }
}
