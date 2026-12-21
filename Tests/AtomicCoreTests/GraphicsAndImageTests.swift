import Testing
@_spi(Host) import AtomicCore

@Suite("GraphicsAndImageTests")
@MainActor
struct GraphicsAndImageTests {
    @Test
    func testContentModeAndAspectRatio() {
        #expect(ContentMode.fit != ContentMode.fill)

        let img = Image("sample")
            .resizable()
        #expect(img.isResizable == true)

        let paint = ImagePaint(image: img, scale: 2.0)
        #expect(paint.scale == 2.0)
    }

    @Test
    @MainActor
    func testAspectRatioViewModifiers() {
        let view = Text("Graphic Label")
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .scaledToFit()
            .scaledToFill()

        _ = view
    }
}
