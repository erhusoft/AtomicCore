import Testing
import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(WinCoreGraphics)
import WinCoreGraphics
#endif
@testable import AtomicCore

@Suite("Core Extension Types Batch 65 Tests")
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
        #expect(AttributeScopes.swiftUI == AttributeScopes.SAGSwiftUIAttributes())

        let proxy = AttributeContainerProxy(count: 3)
        #expect(proxy.count == 3)

        let lookup = AttributeDynamicLookup(identifier: "custom-lookup")
        #expect(lookup.identifier == "custom-lookup")

        let bgAttr = BackgroundColorAttribute.color(.red)
        #expect(bgAttr == .color(.red))

        let glyph = AdaptiveImageGlyphAttribute.glyphName("star")
        #expect(glyph == .glyphName("star"))

        let def = AnyDefinition(name: "Custom")
        #expect(def.name == "Custom")
    }
}
