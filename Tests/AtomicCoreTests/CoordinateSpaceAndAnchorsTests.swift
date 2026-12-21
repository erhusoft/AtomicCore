import Testing
@testable import AtomicCore

@Suite("CoordinateSpaceAndAnchorsTests")
@MainActor
struct CoordinateSpaceAndAnchorsTests {
    @Test
    func testCoordinateSpaces() {
        let global = GlobalCoordinateSpace.global
        #expect(global.coordinateSpace == .global)

        let local = LocalCoordinateSpace.local
        #expect(local.coordinateSpace == .local)

        let named = NamedCoordinateSpace.named("CustomSpace")
        #expect(named.coordinateSpace == .named("CustomSpace"))
    }

    @Test
    func testGeometryReaderAndProxy() {
        var measuredWidth: Double = 0
        let reader = GeometryReader { proxy in
            let frame = proxy.frame(in: .local)
            measuredWidth = frame.size.width
            return Text("Size: \(proxy.size.width)")
        }

        #expect(reader.content is (GeometryProxy) -> Text)
    }

    @Test
    func testAnchorSubscript() {
        let anchor = Anchor(value: LayoutRect(origin: .zero, size: LayoutSize(width: 50, height: 50)))
        let proxy = GeometryProxy(size: LayoutSize(width: 100, height: 100))
        let extractedRect = proxy[anchor]
        #expect(extractedRect.size.width == 50)
        #expect(extractedRect.size.height == 50)
    }
}
