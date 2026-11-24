import Testing
import Foundation
@testable import SAGCore

@Suite("Shape Lines, Shape Style Shapes, and Overlay Modifiers Tests")
struct ShapeLinesAndOverlayModifiersTests {

    @Test("_ShapeLineIntersection path and shapes")
    func shapeLineIntersectionBasics() {
        let r = Rectangle()
        let c = Circle()
        let lineIntersection = _ShapeLineIntersection(shape1: r, shape2: c)
        let path = lineIntersection.path(in: LayoutRect(origin: .zero, size: LayoutSize(width: 100, height: 100)))
        #expect(!path.isEmpty)
        #expect(lineIntersection.shape1 == r)
        #expect(lineIntersection.shape2 == c)
    }

    @Test("_ShapeLineSubtraction path and shapes")
    func shapeLineSubtractionBasics() {
        let r = Rectangle()
        let c = Circle()
        let lineSubtraction = _ShapeLineSubtraction(shape1: r, shape2: c)
        let path = lineSubtraction.path(in: LayoutRect(origin: .zero, size: LayoutSize(width: 100, height: 100)))
        #expect(!path.isEmpty)
        #expect(lineSubtraction.shape1 == r)
        #expect(lineSubtraction.shape2 == c)
    }

    @Test("_ShapeStyle_Shape path and style")
    func shapeStyleShapeBasics() {
        let shape = Circle()
        let wrapper = _ShapeStyle_Shape(shape: shape)
        let path = wrapper.path(in: LayoutRect(origin: .zero, size: LayoutSize(width: 80, height: 80)))
        #expect(!path.isEmpty)
        #expect(wrapper.shape == shape)
    }

    @Test("_ShapeStyle_ShapeType creation")
    func shapeStyleShapeTypeBasics() {
        let shapeType = _ShapeStyle_ShapeType<Circle>()
        #expect(type(of: shapeType) == _ShapeStyle_ShapeType<Circle>.self)
    }

    @Test("_OverlayStyleModifier style and alignment")
    func overlayStyleModifierBasics() {
        let modifier = _OverlayStyleModifier(style: Color.red, alignment: .bottomTrailing)
        #expect(modifier.style == Color.red)
        #expect(modifier.alignment == .bottomTrailing)

        let view = Text("OverlayStyle").modifier(modifier)
        #expect(view.modifier.style == Color.red)
        #expect(view.modifier.alignment == .bottomTrailing)
    }

    @Test("_ScrollClipEffect creation")
    func scrollClipEffectBasics() {
        let effect = _ScrollClipEffect()
        let view = Text("Clip").modifier(effect)
        #expect(type(of: view.modifier) == _ScrollClipEffect.self)
    }

    @Test("_MatchedGeometryEffect properties")
    func matchedGeometryEffectBasics() {
        let effect = _MatchedGeometryEffect(id: "tag1", namespace: "ns1")
        #expect(effect.id == "tag1")
        #expect(effect.namespace == "ns1")

        let view = Text("Matched").modifier(effect)
        #expect(view.modifier.id == "tag1")
    }
}
