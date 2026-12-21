import Testing
@testable import AtomicCore

@Suite("VisualModifiersTests")
@MainActor
struct VisualModifiersTests {
    @Test
    func testBackgroundAndOverlayModifiers() {
        let text = Text("Base")
            .background(Color.red, alignment: .bottom)
            .overlay(Text("Front"), alignment: .top)

        #expect(text.modifier.overlay == Text("Front"))
        #expect(text.modifier.alignment == .top)
        #expect(text.content.modifier.background == Color.red)
        #expect(text.content.modifier.alignment == .bottom)
    }

    @Test
    func testShapeBackgroundAndOverlayModifiers() {
        let text = Text("Shape")
            .background(Color.blue, in: Capsule())
            .overlay(Color.green, in: Circle())

        #expect(text.modifier.shape is Circle)
        #expect(text.content.modifier.shape is Capsule)
    }

    @Test
    func testOpacityAndClipShapeModifiers() {
        let text = Text("Clipped")
            .opacity(0.75)
            .clipShape(RoundedRectangle(cornerRadius: 8))

        #expect(text.content.modifier.opacity == 0.75)
        #expect(text.modifier.shape is RoundedRectangle)
    }

    @Test
    func testMaskAndShadowModifiers() {
        let text = Text("Masked")
            .mask(Circle())
            .shadow(color: Color.black, radius: 4, x: 2, y: 3)

        #expect(text.content.modifier.mask is Circle)
        #expect(text.modifier.color == Color.black)
        #expect(text.modifier.radius == 4)
        #expect(text.modifier.offset.width == 2)
        #expect(text.modifier.offset.height == 3)
    }

    @Test
    func testShadowStyleAndBackgroundProminence() {
        let drop = ShadowStyle.drop(radius: 5, x: 1, y: 2)
        #expect(!drop.isInner)
        #expect(drop.radius == 5)
        #expect(drop.x == 1)
        #expect(drop.y == 2)

        let inner = ShadowStyle.inner(radius: 3)
        #expect(inner.isInner)
        #expect(inner.radius == 3)

        #expect(BackgroundProminence.standard != BackgroundProminence.increased)
    }
}
