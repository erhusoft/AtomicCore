import Testing
import Foundation
@testable import AtomicCore

@Suite("Geometry and Spacing Modifiers and Views Tests")
@MainActor
struct GeometryAndSpacingModifiersAndViewsTests {

    @Test("_GeometryActionModifier action invocation")
    func geometryActionModifierBasics() {
        var capturedProxy: GeometryProxy?
        let modifier = _GeometryActionModifier { proxy in
            capturedProxy = proxy
        }
        let testProxy = GeometryProxy(size: LayoutSize(width: 250, height: 120))
        modifier.action(testProxy)
        #expect(capturedProxy?.size == CGSize(width: 250, height: 120))

        let view = Text("Action").modifier(modifier)
        #expect(type(of: view.modifier) == _GeometryActionModifier.self)
    }

    @Test("_GeometryActionModifier2 action invocation")
    func geometryActionModifier2Basics() {
        var count = 0
        let modifier = _GeometryActionModifier2 { _ in
            count += 1
        }
        modifier.action(GeometryProxy(size: LayoutSize(width: 50, height: 50)))
        #expect(count == 1)

        let view = Text("Action2").modifier(modifier)
        #expect(type(of: view.modifier) == _GeometryActionModifier2.self)
    }

    @Test("_GeometryGroupEffect creation")
    func geometryGroupEffectBasics() {
        let effect = _GeometryGroupEffect()
        let view = Text("Group").modifier(effect)
        #expect(type(of: view.modifier) == _GeometryGroupEffect.self)
    }

    @Test("_HSpacer minLength and body")
    func hspacerBasics() {
        let spacer = _HSpacer(minLength: 16)
        #expect(spacer.minLength == 16)

        let defaultSpacer = _HSpacer()
        #expect(defaultSpacer.minLength == nil)
        #expect(spacer == _HSpacer(minLength: 16))
    }

    @Test("_VSpacer minLength and body")
    func vspacerBasics() {
        let spacer = _VSpacer(minLength: 24)
        #expect(spacer.minLength == 24)

        let defaultSpacer = _VSpacer()
        #expect(defaultSpacer.minLength == nil)
        #expect(spacer == _VSpacer(minLength: 24))
    }

    @Test("_TextBaselineRelativeSpacer properties")
    func textBaselineRelativeSpacerBasics() {
        let spacer = _TextBaselineRelativeSpacer(
            baselineDistance: 12.0,
            direction: .bottom
        )
        #expect(spacer.baselineDistance == 12.0)
        #expect(spacer.direction == .bottom)
    }
}
