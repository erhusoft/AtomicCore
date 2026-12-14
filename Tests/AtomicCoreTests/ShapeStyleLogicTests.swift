import XCTest
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(WinCoreGraphics)
import WinCoreGraphics
#endif
@testable import AtomicCore

final class ShapeStyleLogicTests: XCTestCase {
    func testShapeStyleModifiers() {
        let style: any ShapeStyle = Color.red

        let op = style.opacity(0.5)
        XCTAssertNotNil(op)

        let blend = style.blendMode(.multiply)
        XCTAssertNotNil(blend)

        let shadow = style.shadow(.drop(color: .black, radius: 2))
        XCTAssertNotNil(shadow)

        let anchored = style.in(CGRect(x: 0, y: 0, width: 50, height: 50))
        XCTAssertNotNil(anchored)

        let sec = style.secondary
        XCTAssertNotNil(sec)

        let tert = style.tertiary
        XCTAssertNotNil(tert)

        let quat = style.quaternary
        XCTAssertNotNil(quat)

        let quin = style.quinary
        XCTAssertNotNil(quin)

        // Color specific opacity
        let c = Color.red.opacity(0.5)
        XCTAssertEqual(c.opacity, 0.5)
    }

    func testShapeStyleHooks() {
        var shape = _ShapeStyle_Shape()
        var shapeType = _ShapeStyle_ShapeType()

        Color.blue._apply(to: &shape)
        Color._apply(to: &shapeType)
    }
}
