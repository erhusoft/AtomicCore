import Testing
@_spi(Host) import AtomicCore

@Suite("ShapeModifiersTests")
@MainActor
struct ShapeModifiersTests {
    @Test
    func testCapsuleGeometry() {
        let capsule = Capsule()
        let rect = LayoutRect(origin: .zero, size: LayoutSize(width: 100, height: 40))
        let path = capsule.path(in: rect)
        #expect(!path.isEmpty)
    }

    @Test
    func testFillAndStrokeModifiers() {
        let rect = Rectangle()
        let filled = rect.fill(Color.blue, style: FillStyle(eoFill: true))
        #expect(filled.fillStyle.isEOFilled == true)

        let stroked = rect.stroke(Color.red, lineWidth: 4.0)
        #expect(stroked.strokeStyle.lineWidth == 4.0)

        let borderStroked = rect.strokeBorder(Color.green, lineWidth: 2.0)
        #expect(borderStroked.strokeStyle.lineWidth == 2.0)

        let trimmed = rect.trim(from: 0.2, to: 0.8)
        #expect(trimmed.startFraction == 0.2)
        #expect(trimmed.endFraction == 0.8)
    }
}
