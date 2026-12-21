import Testing
import Foundation
@testable import AtomicCore

@Suite("LayoutValueKey and ShapeView Tests")
@MainActor
struct LayoutValueKeyAndShapeViewTests {
    // MARK: - LayoutValueKey Tests
    struct PriorityLayoutKey: LayoutValueKey {
        static let defaultValue: Int = 0
    }

    @Test("LayoutValues storage and subscript")
    func testLayoutValues() {
        var values = LayoutValues()
        #expect(values[PriorityLayoutKey.self] == 0)

        values[PriorityLayoutKey.self] = 10
        #expect(values[PriorityLayoutKey.self] == 10)
    }

    @Test("View.layoutValue modifier")
    func testViewLayoutValueModifier() {
        let view = Color.red.layoutValue(key: PriorityLayoutKey.self, value: 5)
        #expect(view != nil)
    }

    // MARK: - ShapeView Tests
    @Test("ShapeView protocol conformances")
    func testShapeViewConformances() {
        let fillView = Circle().fill(Color.blue)
        #expect(fillView.shape is Circle)

        let strokeView = Rectangle().stroke(Color.red, lineWidth: 2)
        #expect(strokeView.shape is Rectangle)

        let strokeBorderView = Rectangle().strokeBorder(Color.green, lineWidth: 1)
        #expect(strokeBorderView.shape is Rectangle)
    }

    // MARK: - Keyframe Protocols Tests
    struct SimpleKeyframes: Keyframes {
        typealias Value = Double

        var body: EmptyKeyframes<Double> {
            EmptyKeyframes<Double>()
        }

        func _resolve(into resolved: inout _ResolvedKeyframes<Double>, initialValue: Double, initialVelocity: Double?) {
            // Test resolution hook
        }
    }

    @Test("Keyframes protocol implementation")
    func testKeyframesProtocol() {
        let kf = SimpleKeyframes()
        var resolved = _ResolvedKeyframes<Double>()
        kf._resolve(into: &resolved, initialValue: 1.0, initialVelocity: 0.0)
    }
}
