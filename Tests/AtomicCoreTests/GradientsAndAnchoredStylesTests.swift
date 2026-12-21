import Testing
import Foundation
@testable import AtomicCore

@Suite("Gradients and Anchored Shape Styles Tests")
@MainActor
struct GradientsAndAnchoredStylesTests {

    @Test("_AnyLinearGradient creation and stops")
    func anyLinearGradientBasics() {
        let stops = [
            Gradient.Stop(color: Color.red, location: 0.0),
            Gradient.Stop(color: Color.blue, location: 1.0)
        ]
        let grad = _AnyLinearGradient(
            stops: stops,
            startPoint: UnitPoint.topLeading,
            endPoint: UnitPoint.bottomTrailing
        )
        #expect(grad.stops.count == 2)
        #expect(grad.startPoint == UnitPoint.topLeading)
        #expect(grad.endPoint == UnitPoint.bottomTrailing)
    }

    @Test("_AnyRadialGradient creation and radii")
    func anyRadialGradientBasics() {
        let stops = [
            Gradient.Stop(color: Color.white, location: 0.0),
            Gradient.Stop(color: Color.black, location: 1.0)
        ]
        let grad = _AnyRadialGradient(
            stops: stops,
            center: UnitPoint.center,
            startRadius: 10,
            endRadius: 100
        )
        #expect(grad.stops.count == 2)
        #expect(grad.center == UnitPoint.center)
        #expect(grad.startRadius == 10)
        #expect(grad.endRadius == 100)
    }

    @Test("_AnyAngularGradient creation and angles")
    func anyAngularGradientBasics() {
        let stops = [
            Gradient.Stop(color: Color.yellow, location: 0.0),
            Gradient.Stop(color: Color.green, location: 1.0)
        ]
        let grad = _AnyAngularGradient(
            stops: stops,
            center: UnitPoint.center,
            startAngle: Angle(radians: 0),
            endAngle: Angle(radians: .pi * 2)
        )
        #expect(grad.stops.count == 2)
        #expect(grad.center == UnitPoint.center)
        #expect(grad.startAngle.radians == 0)
        #expect(grad.endAngle.radians == .pi * 2)
    }

    @Test("_AnyEllipticalGradient creation and fractions")
    func anyEllipticalGradientBasics() {
        let stops = [
            Gradient.Stop(color: Color.red, location: 0.0),
            Gradient.Stop(color: Color.clear, location: 1.0)
        ]
        let grad = _AnyEllipticalGradient(
            stops: stops,
            center: UnitPoint.center,
            startRadiusFraction: 0.1,
            endRadiusFraction: 0.9
        )
        #expect(grad.stops.count == 2)
        #expect(grad.center == UnitPoint.center)
        #expect(grad.startRadiusFraction == 0.1)
        #expect(grad.endRadiusFraction == 0.9)
    }

    @Test("_AnchoredShapeStyle styling and bounds mapping")
    func anchoredShapeStyleBasics() {
        let baseStyle = Color.blue
        let anchored = _AnchoredShapeStyle(style: baseStyle, bounds: LayoutRect(x: 10, y: 10, width: 200, height: 100))
        #expect(anchored.bounds.origin.x == 10)
        #expect(anchored.bounds.size.width == 200)
    }
}
