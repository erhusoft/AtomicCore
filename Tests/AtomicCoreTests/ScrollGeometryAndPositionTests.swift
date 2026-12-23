import Testing
import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(AtomicGraphics)
import AtomicGraphics
#endif
@testable import AtomicCore

@Suite("ScrollGeometryAndPositionTests")
@MainActor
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
        // What is within the insets, from where the content is scrolled to.
        #expect(geom.bounds == CGRect(x: 0, y: 50, width: 300, height: 600))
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
    func platformGeometryPropertiesSupportNestedMutation() {
        var geometry = ScrollGeometry(contentSize: CGSize(width: 80, height: 120))
        geometry.contentOffset.x = -12.5
        geometry.containerSize.height = 64
        #expect(geometry.visibleRect == CGRect(x: -12.5, y: 0, width: 0, height: 64))
        #expect(geometry.bounds == geometry.visibleRect)
        #expect(geometry.contentSize == CGSize(width: 80, height: 120))

        var position = ScrollPosition()
        position.scrollTo(point: geometry.visibleRect.origin)
        #expect(position.point == CGPoint(x: -12.5, y: 0))

        var target = ScrollTarget(rect: geometry.visibleRect)
        target.rect.origin.y += 23
        target.velocity.dx = -4
        #expect(target.rect.origin == CGPoint(x: -12.5, y: 23))
        #expect(target.velocity == CGVector(dx: -4, dy: 0))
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
