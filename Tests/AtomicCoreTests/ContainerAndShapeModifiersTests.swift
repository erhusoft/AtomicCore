import Testing
import Foundation
@testable import AtomicCore

@Suite("Container and Shape Modifiers Tests")
@MainActor
struct ContainerAndShapeModifiersTests {

    @Test("_ContainerShapeModifier wraps shape")
    func containerShapeModifierBasics() {
        let modifier = _ContainerShapeModifier(shape: Circle())
        let view = Text("Shape").modifier(modifier)
        #expect(view.modifier.shape is Circle)
    }

    @Test("_ContainerRoundedRectangularShapeModifier properties")
    func containerRoundedRectangularModifierBasics() {
        let rounded = RoundedRectangle(cornerRadius: 12)
        let modifier = _ContainerRoundedRectangularShapeModifier(shape: rounded)
        let view = Text("Rounded").modifier(modifier)
        #expect(view.modifier.shape.cornerSize.width == 12)
    }

    @Test("_ContainerValueWritingModifier writes values into container proxy")
    func containerValueWritingModifierBasics() {
        struct CustomKey: Sendable {
            static let defaultValue: Int = 0
        }
        let modifier = _ContainerValueWritingModifier(key: CustomKey.self, value: 42)
        let view = Text("Value").modifier(modifier)
        #expect(view.modifier.value == 42)
    }

    @Test("_ContentShapeKindModifier applies kind and shape")
    func contentShapeKindModifierBasics() {
        let modifier = _ContentShapeKindModifier(shape: Rectangle(), eoFill: true)
        let view = Text("Kind").modifier(modifier)
        #expect(view.modifier.shape is Rectangle)
        #expect(view.modifier.eoFill == true)
    }

    @Test("_ContentShapeModifier applies shape and eoFill")
    func contentShapeModifierBasics() {
        let modifier = _ContentShapeModifier(shape: AnyShape(Circle()), eoFill: false, kind: .interaction)
        let view = Text("Shape").modifier(modifier)
        let path = view.modifier.shape.path(in: LayoutRect(origin: .zero, size: LayoutSize(width: 50, height: 50)))
        #expect(!path.isEmpty)
        #expect(view.modifier.eoFill == false)
    }

    @Test("_ContrastEffect properties")
    func contrastEffectBasics() {
        let effect = _ContrastEffect(amount: 1.5)
        #expect(effect.amount == 1.5)
        let view = Text("Contrast").modifier(effect)
        #expect(view.modifier.amount == 1.5)
    }
}
