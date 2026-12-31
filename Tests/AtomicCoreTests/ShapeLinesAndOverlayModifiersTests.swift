import Testing
import Foundation
@testable import AtomicCore

@Suite("Shape Lines, Shape Style Shapes, and Overlay Modifiers Tests")
@MainActor
struct ShapeLinesAndOverlayModifiersTests {

    #if canImport(CoreGraphics)
    // Shape operations use the path operations of CoreGraphics, which Windows does not have yet.
    @Test("_ShapeLineIntersection path and shapes")
    func shapeLineIntersectionBasics() {
        let r = Rectangle()
        let c = Circle()
        // The lines of the circle inside of the rectangle are all of them; the ones of the rectangle only touch it.
        let lineIntersection = _ShapeLineIntersection(shape1: c, shape2: r)
        let path = lineIntersection.path(in: LayoutRect(origin: .zero, size: LayoutSize(width: 100, height: 100)))
        #expect(!path.isEmpty)
        #expect(lineIntersection.shape1 == c)
        #expect(lineIntersection.shape2 == r)
    }
    #endif

    #if canImport(CoreGraphics)
    // Shape operations use the path operations of CoreGraphics, which Windows does not have yet.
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
    #endif

    @Test("_ShapeStyle_Shape creation")
    func shapeStyleShapeBasics() {
        let wrapper = _ShapeStyle_Shape()
        #expect(type(of: wrapper) == _ShapeStyle_Shape.self)
    }

    @Test("_ShapeStyle_ShapeType creation")
    func shapeStyleShapeTypeBasics() {
        let shapeType = _ShapeStyle_ShapeType()
        #expect(type(of: shapeType) == _ShapeStyle_ShapeType.self)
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
