import Testing
import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(AtomicGraphics)
import AtomicGraphics
#endif
@testable import AtomicCore

@Suite("Core Protocols Tests")
@MainActor
struct CoreProtocolsTests {
    // MARK: - CustomAnimation Test
    struct TestPulseAnimation: CustomAnimation {
        var duration: Double = 1.0

        func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
            if time >= duration { return value }
            let fraction = time / duration
            var result = value
            result.scale(by: fraction)
            return result
        }
    }

    @Test("CustomAnimation protocol methods and defaults")
    func testCustomAnimation() {
        let anim = TestPulseAnimation(duration: 2.0)
        var ctx = AnimationContext<Double>()

        let val = anim.animate(value: 100.0, time: 1.0, context: &ctx)
        #expect(val == 50.0)

        let vel = anim.velocity(value: 100.0, time: 1.0, context: ctx)
        #expect(vel == nil)

        let shouldMerge = anim.shouldMerge(previous: Animation.linear, value: 100.0, time: 1.0, context: &ctx)
        #expect(!shouldMerge)
    }

    // MARK: - InsettableShape Test
    @Test("InsettableShape Rectangle and Circle strokeBorder")
    func testInsettableShapes() {
        let rect = Rectangle()
        let insetRect = rect.inset(by: 5.0)
        #expect(insetRect.amount == 5.0)

        let doubledInset = insetRect.inset(by: 2.0)
        #expect(doubledInset.amount == 7.0)

        let circle = Circle()
        let insetCircle = circle.inset(by: 10.0)
        #expect(insetCircle.amount == 10.0)

        // Path inset checking
        let bounds = LayoutRect(origin: .zero, size: LayoutSize(width: 100, height: 100))
        let path = insetRect.path(in: bounds)
        #expect(path.boundingRect.width == 90.0)
        #expect(path.boundingRect.height == 90.0)

        // strokeBorder compilation check
        let borderedView = rect.strokeBorder(Color.blue, lineWidth: 2)
        #expect(borderedView != nil)
    }

    @Test
    func insetShapesKeepFractionalAmountsAndClampCollapsedDimensions() {
        let bounds = LayoutRect(x: -5, y: 10, width: 12, height: 20)
        var shape = Rectangle().inset(by: 2)
        shape.amount = -1.5
        #expect(shape.path(in: bounds).boundingRect == LayoutRect(x: -6.5, y: 8.5, width: 15, height: 23))

        let collapsed = shape.inset(by: 9)
        #expect(collapsed.amount == 7.5)
        #expect(collapsed.path(in: bounds).boundingRect == LayoutRect(x: 2.5, y: 17.5, width: 0, height: 5))
    }

    // MARK: - DynamicViewContent Test
    @Test("DynamicViewContent conformance on ForEach and ModifiedContent")
    func testDynamicViewContent() {
        let data = [1, 2, 3]
        let forEach = ForEach(data, id: \.self) { num in
            Text("\(num)")
        }

        #expect(forEach.data.count == 3)
        #expect(Array(forEach.data) == [1, 2, 3])

        let modified = forEach.padding()
        #expect(modified.data.count == 3)
    }

    // MARK: - EnvironmentalModifier Test
    struct TestEnvironmentModifier: EnvironmentalModifier {
        typealias ResolvedModifier = _PaddingLayout

        func resolve(in environment: EnvironmentValues) -> _PaddingLayout {
            _PaddingLayout(insets: EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10))
        }
    }

    @Test("EnvironmentalModifier static properties")
    func testEnvironmentalModifier() {
        #expect(TestEnvironmentModifier._requiresMainThread)
        #expect(TestEnvironmentModifier._tracksEnvironmentDependencies)

        let mod = TestEnvironmentModifier()
        let resolved = mod.resolve(in: EnvironmentValues())
        #expect(resolved.insets?.top == 10)
    }

    // MARK: - AnimationStateKey Test
    struct TestVelocityStateKey: AnimationStateKey {
        static let defaultValue: Double = 42.0
    }

    @Test("AnimationStateKey subscript access")
    func testAnimationStateKey() {
        var state = AnimationState<Double>(value: 0.0)
        #expect(state[TestVelocityStateKey.self] == 42.0)

        state[TestVelocityStateKey.self] = 100.0
        #expect(state[TestVelocityStateKey.self] == 100.0)
    }
}
