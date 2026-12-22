import Testing
import Foundation
@_spi(Host) @testable import AtomicCore

@Suite("Curves, Timing, and Internal Modifiers Tests")
@MainActor
struct CurvesTimingAndModifiersTests {

    @Test("UnitCurve pre-defined curves and evaluation")
    func unitCurveBasics() {
        let linear = UnitCurve.linear
        #expect(linear.value(at: 0.0) == 0.0)
        #expect(linear.value(at: 1.0) == 1.0)
        #expect(linear.value(at: 0.5) == 0.5)

        let easeInOut = UnitCurve.easeInOut
        #expect(easeInOut.value(at: 0.0) == 0.0)
        #expect(easeInOut.value(at: 1.0) == 1.0)
        #expect(easeInOut.value(at: 0.5) == 0.5)

        let easeIn = UnitCurve.easeIn
        #expect(easeIn.value(at: 0.0) == 0.0)
        #expect(easeIn.value(at: 1.0) == 1.0)

        let easeOut = UnitCurve.easeOut
        #expect(easeOut.value(at: 0.0) == 0.0)
        #expect(easeOut.value(at: 1.0) == 1.0)

        let customBezier = UnitCurve.bezier(startControlPoint: LayoutPoint(x: 0.25, y: 0.1), endControlPoint: LayoutPoint(x: 0.25, y: 1.0))
        #expect(customBezier.value(at: 0.0) == 0.0)
        #expect(customBezier.value(at: 1.0) == 1.0)
    }

    @Test("TimeDataSource gives the present in other forms")
    func timeDataSourceBasics() {
        let start = Date(timeIntervalSince1970: 1000)
        #expect(TimeDataSource<Date>.currentDate.value(start) == start)
        #expect(TimeDataSource<Duration>.durationOffset(to: start).value(start.addingTimeInterval(5)) == .seconds(5))
        #expect(TimeDataSource<Range<Date>>.dateRange(startingAt: start).value(start.addingTimeInterval(5))
            == start..<start.addingTimeInterval(5))
    }

    @Test("_AlignmentLayout behavior")
    func alignmentLayoutBasics() {
        let alignLayout = _AlignmentLayout(alignment: .topLeading)
        #expect(alignLayout.alignment == .topLeading)

        let subview1 = LayoutSubview(engine: LayoutEngineBox { _ in LayoutSize(width: 40, height: 20) })
        let subviews = LayoutSubviews(subviews: [subview1])
        var cache = alignLayout.makeCache(subviews: subviews)
        let size = alignLayout.sizeThatFits(proposal: ProposedLayoutSize(width: 100, height: 50), subviews: subviews, cache: &cache)
        #expect(size.width == 40)
        #expect(size.height == 20)
    }

    @Test("_AllowsHitTestingModifier modifier and view extension")
    func allowsHitTestingModifierBasics() {
        let modifier = _AllowsHitTestingModifier(allowsHitTesting: false)
        #expect(!modifier.allowsHitTesting)

        let text = Text("Non interactive").allowsHitTesting(false)
        #expect(text.modifier.allowsHitTesting == false)

        let enabledText = Text("Interactive").allowsHitTesting(true)
        #expect(enabledText.modifier.allowsHitTesting == true)
    }

    @Test("_AlphaThresholdEffect properties and modifier")
    func alphaThresholdEffectBasics() {
        let effect = _AlphaThresholdEffect(threshold: 0.5, color: Color.red)
        #expect(effect.threshold == 0.5)
        #expect(effect.color == Color.red)
    }
}
