import Testing
import Foundation
@testable import AtomicCore

@Suite("MeshGradientAndMoveTransitionsTests")
@MainActor
struct MeshGradientAndMoveTransitionsTests {
    @Test
    func testMaterialActiveAppearance() {
        var env = EnvironmentValues()
        #expect(env.materialActiveAppearance == .automatic)

        env.materialActiveAppearance = .active
        #expect(env.materialActiveAppearance == .active)

        let view = Text("Active Material").materialActiveAppearance(.inactive)
        let _ = view
    }

    @Test
    func testMoveTransitionAndKeyframe() {
        let move = MoveTransition(edge: .top)
        #expect(move.edge == .top)

        let moveKeyframe = MoveKeyframe(5.0)
        #expect(moveKeyframe.toValue == 5.0)
    }

    @Test
    func testMeshGradient() {
        let mesh = MeshGradient(
            width: 2,
            height: 2,
            points: [
                SIMD2(0, 0), SIMD2(1, 0),
                SIMD2(0, 1), SIMD2(1, 1)
            ],
            colors: [.red, .green, .blue, .yellow]
        )
        #expect(mesh.width == 2)
        #expect(mesh.height == 2)
        #expect(mesh.colors == .colors([.red, .green, .blue, .yellow]))
    }
}
