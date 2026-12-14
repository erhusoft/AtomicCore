import Testing
import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(WinCoreGraphics)
import WinCoreGraphics
#endif
@testable import AtomicCore

@Suite("ScrollGeometryAndPositionTests")
struct ScrollGeometryAndPositionTests {
    @Test
    func testScrollGeometry() {
        let geom = ScrollGeometry(
            contentOffset: CGPoint(x: 0, y: 50),
            contentSize: CGSize(width: 300, height: 1000),
            contentInsets: EdgeInsets(top: 10, leading: 0, bottom: 10, trailing: 0),
            containerSize: CGSize(width: 300, height: 600)
        )

        #expect(geom.visibleRect.origin.y == 50)
        #expect(geom.visibleRect.size.height == 600)
        #expect(geom.bounds.size.height == 1000)
    }

    @Test
    func testScrollPosition() {
        let pos1 = ScrollPosition(edge: .top)
        let pos2 = ScrollPosition.topLeading
        #expect(pos1 == pos2)

        let posId = ScrollPosition(id: "item42")
        let _ = posId
    }

    @Test
    func testScrollTarget() {
        let target = ScrollTarget(rect: CGRect(x: 0, y: 100, width: 200, height: 200), velocity: CGVector(dx: 0, dy: 15))
        #expect(target.rect.origin.y == 100)
        #expect(target.velocity.dy == 15)
    }

    @Test
    func testSectionCollectionAndConfiguration() {
        let collection = SectionCollection(count: 3)
        #expect(collection.count == 3)

        let config = SectionConfiguration(isExpanded: false)
        #expect(!config.isExpanded)
    }

    @Test
    func testScrollModifiers() {
        var pos = ScrollPosition.topLeading
        let binding = Binding(get: { pos }, set: { pos = $0 })

        let view = Text("Scroll Content")
            .scrollPosition(binding)
            .onScrollGeometryChange(for: Double.self, of: { $0.contentOffset.y }, action: { old, new in
                _ = old
                _ = new
            })

        let _ = view
    }
}
