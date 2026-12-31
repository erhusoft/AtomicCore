import Testing
@testable import AtomicCore

/// A path through the `CGPath` of Core Graphics: on macOS Apple's, on Windows that of AtomicGraphics with Apple's names.
@Suite struct CoreGraphicsPathTests {
    private var sample: Path {
        var path = Path()
        path.move(to: LayoutPoint(x: 1, y: 2))
        path.addLine(to: LayoutPoint(x: 10, y: 2))
        path.addQuadCurve(to: LayoutPoint(x: 10, y: 12), control: LayoutPoint(x: 14, y: 6))
        path.addCurve(to: LayoutPoint(x: 1, y: 12), control1: LayoutPoint(x: 7, y: 15), control2: LayoutPoint(x: 4, y: 15))
        path.closeSubpath()
        return path
    }

    @Test func aPathGoesThroughCoreGraphicsAndBack() {
        #expect(Path(sample.cgPath).elements == sample.elements)
    }

    @Test func theElementsOfACGPathAreReadInOrderWithTheirPoints() {
        let path = CGMutablePath()
        #expect(path.isEmpty)
        path.move(to: LayoutPoint(x: 0, y: 0))
        path.addQuadCurve(to: LayoutPoint(x: 4, y: 0), control: LayoutPoint(x: 2, y: 3))
        path.closeSubpath()
        var read: [(CGPathElementType, [Double])] = []
        path.applyWithBlock { element in
            let count = switch element.pointee.type {
            case .moveToPoint, .addLineToPoint: 1
            case .addQuadCurveToPoint: 2
            case .addCurveToPoint: 3
            default: 0
            }
            let points = (0..<count).flatMap { [Double(element.pointee.points[$0].x), Double(element.pointee.points[$0].y)] }
            read.append((element.pointee.type, points))
        }
        #expect(!path.isEmpty)
        #expect(read.map(\.0) == [.moveToPoint, .addQuadCurveToPoint, .closeSubpath])
        #expect(read.map(\.1) == [[0, 0], [2, 3, 4, 0], []])
    }
}
