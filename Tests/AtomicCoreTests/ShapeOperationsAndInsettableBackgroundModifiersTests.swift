import Testing
import Foundation
@testable import AtomicCore

@Suite("Shape Operations and Insettable Background Modifiers Tests")
@MainActor
struct ShapeOperationsAndInsettableBackgroundModifiersTests {

    #if canImport(CoreGraphics)
    // Shape operations use the path operations of CoreGraphics, which Windows does not have yet.
    @Test("_ShapeIntersection path in rect")
    func shapeIntersectionBasics() {
        let r1 = Rectangle()
        let c1 = Circle()
        let intersection = _ShapeIntersection(shape1: r1, shape2: c1)
        let path = intersection.path(in: LayoutRect(origin: .zero, size: LayoutSize(width: 100, height: 100)))
        #expect(!path.isEmpty)
        #expect(intersection.shape1 == r1)
        #expect(intersection.shape2 == c1)
    }
    #endif

    #if canImport(CoreGraphics)
    // Shape operations use the path operations of CoreGraphics, which Windows does not have yet.
    @Test("_ShapeUnion path in rect")
    func shapeUnionBasics() {
        let r1 = Rectangle()
        let c1 = Circle()
        let union = _ShapeUnion(shape1: r1, shape2: c1)
        let path = union.path(in: LayoutRect(origin: .zero, size: LayoutSize(width: 100, height: 100)))
        #expect(!path.isEmpty)
        #expect(union.shape1 == r1)
        #expect(union.shape2 == c1)
    }
    #endif

    #if canImport(CoreGraphics)
    // Shape operations use the path operations of CoreGraphics, which Windows does not have yet.
    @Test("_ShapeSubtraction path in rect")
    func shapeSubtractionBasics() {
        let r1 = Rectangle()
        let c1 = Circle()
        let subtraction = _ShapeSubtraction(shape1: r1, shape2: c1)
        let path = subtraction.path(in: LayoutRect(origin: .zero, size: LayoutSize(width: 100, height: 100)))
        #expect(!path.isEmpty)
        #expect(subtraction.shape1 == r1)
        #expect(subtraction.shape2 == c1)
    }
    #endif

    #if canImport(CoreGraphics)
    // Shape operations use the path operations of CoreGraphics, which Windows does not have yet.
    @Test("_ShapeSymmetricDifference path in rect")
    func shapeSymmetricDifferenceBasics() {
        let r1 = Rectangle()
        let c1 = Circle()
        let symDiff = _ShapeSymmetricDifference(shape1: r1, shape2: c1)
        let path = symDiff.path(in: LayoutRect(origin: .zero, size: LayoutSize(width: 100, height: 100)))
        #expect(!path.isEmpty)
        #expect(symDiff.shape1 == r1)
        #expect(symDiff.shape2 == c1)
    }
    #endif

    @Test("_SizedShape path and size")
    func sizedShapeBasics() {
        let sized = _SizedShape(shape: Circle(), size: CGSize(width: 40, height: 40))
        #expect(sized.size == CGSize(width: 40, height: 40))
        let path = sized.path(in: LayoutRect(origin: .zero, size: LayoutSize(width: 100, height: 100)))
        #expect(!path.isEmpty)
    }

    @Test("_StrokedShape stroke style")
    func strokedShapeBasics() {
        let stroked = _StrokedShape(shape: Rectangle(), style: StrokeStyle(lineWidth: 4))
        #expect(stroked.style.lineWidth == 4)
        let path = stroked.path(in: LayoutRect(origin: .zero, size: LayoutSize(width: 100, height: 100)))
        #expect(!path.isEmpty)
    }

    @Test("_InsettableBackgroundShapeModifier creation")
    func insettableBackgroundShapeModifierBasics() {
        let modifier = _InsettableBackgroundShapeModifier(shape: Circle(), style: Color.blue)
        let view = Text("InsetBg").modifier(modifier)
        #expect(view.modifier.shape == Circle())
        #expect(view.modifier.style == Color.blue)
    }
}
