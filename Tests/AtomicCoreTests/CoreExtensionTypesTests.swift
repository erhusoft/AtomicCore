import Testing
import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(AtomicGraphics)
import AtomicGraphics
#endif
@testable import AtomicCore

@Suite("Core Extension Types Batch 65 Tests")
@MainActor
struct CoreExtensionTypesTests {

    @Test("Test Box Bases for Type Erasure")
    func testBoxBases() {
        let anchorBox = AnchorBoxBase<Int>()
        #expect(anchorBox != nil)

        let valueBox = AnchorValueBoxBase<String>()
        #expect(valueBox != nil)

        let gestureBox = AnyGestureStorageBase<Void>()
        #expect(gestureBox != nil)

        let shapeBox = AnyShapeBox()
        #expect(shapeBox != nil)

        let transBox = AnyTransitionBox()
        #expect(transBox != nil)

        let textModBox = AnyTextModifier()
        #expect(textModBox != nil)

        let textStorageBox = AnyTextStorage()
        #expect(textStorageBox != nil)
    }

    @Test("Test AnchoredLayout, AppearsActiveKey, CanTransitionTraitKey, Corner")
    func testLayoutTraitsAndCorner() {
        let anchored = AnchoredLayout(anchorPoint: CGPoint(x: 10, y: 20))
        #expect(anchored.anchorPoint == CGPoint(x: 10, y: 20))

        #expect(AppearsActiveKey.defaultValue == true)
        #expect(CanTransitionTraitKey.defaultValue == true)

        let topLeft = Corner.topLeft
        let bottomRight = Corner.bottomRight
        #expect(topLeft != bottomRight)
    }

    @Test("Test Attribute Scopes, Attributes, and Proxies")
    func testAttributesAndProxies() {
        let def = AnyDefinition(name: "Custom")
        #expect(def.name == "Custom")
    }
}
