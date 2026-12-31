import Testing
@testable import AtomicCore

/// The outline of a line and what two paths have inside: on macOS Core Graphics makes them, on Windows Direct2D. Both
/// must give the same shapes.
@Suite struct PathOperationsAcrossSystemsTests {
    private let a = Path(LayoutRect(x: 0, y: 0, width: 20, height: 20))
    private let b = Path(LayoutRect(x: 10, y: 10, width: 20, height: 20))

    private func p(_ x: Double, _ y: Double) -> LayoutPoint { LayoutPoint(x: x, y: y) }

    private func isClose(_ r: LayoutRect, _ x: Double, _ y: Double, _ w: Double, _ h: Double) -> Bool {
        abs(r.minX - x) < 0.05 && abs(r.minY - y) < 0.05 && abs(r.width - w) < 0.05 && abs(r.height - h) < 0.05
    }

    @Test func twoPathsAreCombined() {
        let both = a.intersection(b)
        #expect(isClose(both.boundingRect, 10, 10, 10, 10))
        #expect(both.contains(p(15, 15)) && !both.contains(p(5, 5)))

        let either = a.union(b)
        #expect(isClose(either.boundingRect, 0, 0, 30, 30))
        #expect(either.contains(p(5, 5)) && either.contains(p(25, 25)) && !either.contains(p(25, 5)))

        let first = a.subtracting(b)
        #expect(first.contains(p(5, 5)) && !first.contains(p(15, 15)) && !first.contains(p(25, 25)))

        let one = a.symmetricDifference(b)
        #expect(one.contains(p(5, 5)) && one.contains(p(25, 25)) && !one.contains(p(15, 15)))
    }

    @Test func aPathOverItselfIsNormalized() {
        var twice = a
        twice.addPath(a)
        let once = twice.normalized(eoFill: false)
        #expect(isClose(once.boundingRect, 0, 0, 20, 20))
        #expect(once.contains(p(10, 10), eoFill: true))
    }

    @Test func aLineIsCutByAShape() {
        var line = Path()
        line.move(to: p(-10, 5))
        line.addLine(to: p(40, 5))
        #expect(isClose(line.lineIntersection(a).boundingRect, 0, 5, 20, 0))
        let outside = line.lineSubtraction(a)
        #expect(isClose(outside.boundingRect, -10, 5, 50, 0))
        #expect(outside.elements.filter { if case .move = $0 { true } else { false } }.count == 2)
    }

    @Test func theOutlineOfALineHasItsWidthCapsAndDashes() {
        var line = Path()
        line.move(to: p(0, 0))
        line.addLine(to: p(100, 0))
        let butt = line.strokedPath(StrokeStyle(lineWidth: 4))
        #expect(isClose(butt.boundingRect, 0, -2, 100, 4))
        #expect(butt.contains(p(50, 1.5)) && !butt.contains(p(50, 2.5)))

        let square = line.strokedPath(StrokeStyle(lineWidth: 4, lineCap: .square))
        #expect(isClose(square.boundingRect, -2, -2, 104, 4))

        let round = line.strokedPath(StrokeStyle(lineWidth: 4, lineCap: .round))
        #expect(round.contains(p(-1.5, 0)) && !round.contains(p(-1.9, 1.9)))

        let dashed = line.strokedPath(StrokeStyle(lineWidth: 4, dash: [10, 10]))
        #expect(dashed.contains(p(5, 0)) && !dashed.contains(p(15, 0)) && dashed.contains(p(25, 0)))

        let shifted = line.strokedPath(StrokeStyle(lineWidth: 4, dash: [10, 10], dashPhase: 5))
        #expect(shifted.contains(p(2, 0)) && !shifted.contains(p(8, 0)) && shifted.contains(p(18, 0)))
    }

    @Test func theCornerOfALineFollowsItsJoin() {
        var corner = Path()
        corner.move(to: p(0, 0))
        corner.addLine(to: p(20, 0))
        corner.addLine(to: p(20, 20))
        let miter = corner.strokedPath(StrokeStyle(lineWidth: 4, lineJoin: .miter))
        #expect(miter.contains(p(21.8, -1.8)))
        let bevel = corner.strokedPath(StrokeStyle(lineWidth: 4, lineJoin: .bevel))
        #expect(!bevel.contains(p(21.8, -1.8)) && bevel.contains(p(20.5, -0.5)))
        let roundJoin = corner.strokedPath(StrokeStyle(lineWidth: 4, lineJoin: .round))
        #expect(!roundJoin.contains(p(21.8, -1.8)) && roundJoin.contains(p(21.3, -1.3)))
    }
}
