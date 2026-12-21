import Testing
import Foundation
@testable import AtomicCore

@Suite("Layout and Preference Modifiers and Styles Tests")
@MainActor
struct LayoutAndPreferenceModifiersAndStylesTests {

    @Test("_IgnoredByLayoutEffect creation")
    func ignoredByLayoutEffectBasics() {
        let effect = _IgnoredByLayoutEffect()
        let view = Text("Ignored").modifier(effect)
        #expect(type(of: view.modifier) == _IgnoredByLayoutEffect.self)
    }

    @Test("_ImplicitShapeStyle creation")
    func implicitShapeStyleBasics() {
        let style = _ImplicitShapeStyle()
        #expect(type(of: style) == _ImplicitShapeStyle.self)
    }

    @Test("_InsetViewModifier insets")
    func insetViewModifierBasics() {
        let modifier = _InsetViewModifier(insets: EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
        #expect(modifier.insets.top == 8)
        #expect(modifier.insets.leading == 12)

        let view = Text("Inset").modifier(modifier)
        #expect(view.modifier.insets.bottom == 8)
    }

    @Test("_MaskAlignmentEffect alignment")
    func maskAlignmentEffectBasics() {
        let effect = _MaskAlignmentEffect(alignment: .topLeading)
        #expect(effect.alignment == .topLeading)

        let view = Text("MaskAlign").modifier(effect)
        #expect(view.modifier.alignment == .topLeading)
    }

    @Test("_PositionLayout position coordinates")
    func positionLayoutBasics() {
        let layout = _PositionLayout(position: CGPoint(x: 100, y: 150))
        #expect(layout.position.x == 100)
        #expect(layout.position.y == 150)

        let view = Text("Pos").modifier(layout)
        #expect(view.modifier.position == CGPoint(x: 100, y: 150))
    }

    @Test("_OpacityShapeStyle composition")
    func opacityShapeStyleBasics() {
        let baseStyle = Color.red
        let opacityStyle = _OpacityShapeStyle(style: baseStyle, opacity: 0.5)
        #expect(opacityStyle.style == Color.red)
        #expect(opacityStyle.opacity == 0.5)
    }

    @Test("_ShadowShapeStyle properties")
    func shadowShapeStyleBasics() {
        let shadowStyle = _ShadowShapeStyle(
            style: Color.blue,
            color: Color.black,
            radius: 5,
            x: 2,
            y: 4
        )
        #expect(shadowStyle.style == Color.blue)
        #expect(shadowStyle.color == Color.black)
        #expect(shadowStyle.radius == 5)
        #expect(shadowStyle.x == 2)
        #expect(shadowStyle.y == 4)
    }
}
