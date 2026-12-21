import Testing
@testable import AtomicCore

@Suite("LayoutDirectionAndEdgeTests")
@MainActor
struct LayoutDirectionAndEdgeTests {
    @Test
    func testLayoutDirectionEnvironment() {
        var env = EnvironmentValues()
        #expect(env.layoutDirection == .leftToRight)

        env.layoutDirection = .rightToLeft
        #expect(env.layoutDirection == .rightToLeft)
    }

    @Test
    func testEdgesOptionSets() {
        let horizontalEdges: HorizontalEdge.Set = [.leading, .trailing]
        #expect(horizontalEdges == .all)
        #expect(horizontalEdges.contains(.leading))
        #expect(horizontalEdges.contains(.trailing))

        let verticalEdges: VerticalEdge.Set = [.top, .bottom]
        #expect(verticalEdges == .all)
        #expect(verticalEdges.contains(.top))
        #expect(verticalEdges.contains(.bottom))
    }

    @Test
    func testHorizontalDirectionAndRoundedCornerStyle() {
        #expect(HorizontalDirection.allCases.count == 2)
        #expect(RoundedCornerStyle.allCases.contains(.circular))
        #expect(RoundedCornerStyle.allCases.contains(.continuous))
    }

    @Test
    func testLayoutDirectionBehaviorModifier() {
        let view = Text("Directional").layoutDirectionBehavior(.mirrors)
        let _ = view
    }
}
