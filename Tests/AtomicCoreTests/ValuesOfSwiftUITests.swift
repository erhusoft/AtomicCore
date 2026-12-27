import AtomicGraph
import Testing
@_spi(Host) @testable import AtomicCore

/// What SwiftUI 6.5.4, the one of macOS 15.8.3, gives.
@Suite struct ValuesOfSwiftUITests {
    private static let moments = [-0.5, 0, 0.0001, 0.1, 0.25, 0.5, 0.75, 0.9, 0.9999, 1, 1.5]
    private static let curves: [(curve: UnitCurve, isInverse: Bool, values: [Double], velocities: [Double])] = [
        (.easeIn, false,
         [0, 0, 0, 0.017027, 0.093465, 0.315357, 0.621861, 0.839428, 0.999827, 1, 1],
         [0, 0, 0.000378, 0.324183, 0.674598, 1.073978, 1.368289, 1.535074, 1.719366, 0, 0]),
        (.easeIn, true,
         [0, 0, 0.007294, 0.259556, 0.436604, 0.6575, 0.840402, 0.938848, 0.999942, 1, 1],
         [.infinity, .infinity, 36.729218, 1.442522, 1.013477, 0.79, 0.681735, 0.631129, 0.58122, -.infinity, -.infinity]),
        (.easeOut, false,
         [0, 0, 0.000173, 0.160572, 0.378139, 0.684643, 0.906535, 0.982973, 1, 1, 1],
         [1, 1, 1.719366, 1.535074, 1.368289, 1.073978, 0.674598, 0.324183, 0.000378, 0, 0]),
        (.easeOut, true,
         [0, 0, 0.000058, 0.061152, 0.159598, 0.3425, 0.563396, 0.740444, 0.992706, 1, 1],
         [1, 1, 0.58122, 0.631129, 0.681735, 0.79, 1.013477, 1.442522, 36.729218, .infinity, .infinity]),
        (.easeInOut, false,
         [0, 0, 0, 0.019722, 0.129162, 0.5, 0.870838, 0.980278, 1, 1, 1],
         [0, 0, 0.000378, 0.402245, 1.059261, 1.724138, 1.059261, 0.402245, 0.000378, 0, 0]),
        (.easeInOut, true,
         [0, 0, 0.007252, 0.220708, 0.346203, 0.5, 0.653797, 0.779292, 0.992748, 1, 1],
         [.infinity, .infinity, 36.310437, 1.073651, 0.695212, 0.58, 0.695212, 1.073651, 36.310437, .infinity, .infinity]),
        (.circularEaseIn, false,
         [0.133975, 0, 0, 0.005013, 0.031754, 0.133975, 0.338562, 0.56411, 0.985858, 1, .nan],
         [0.57735, 0, 0.0001, 0.100504, 0.258199, 0.57735, 1.133893, 2.064742, 70.705375, .infinity, .nan]),
        (.circularEaseIn, true,
         [.nan, 0, 0.014142, 0.43589, 0.661438, 0.866025, 0.968246, 0.994987, 1, 1, 0.866025],
         [.nan, .infinity, 70.705375, 2.064742, 1.133893, 0.57735, 0.258199, 0.100504, 0.0001, 0, 0.57735]),
        (.circularEaseOut, false,
         [.nan, 0, 0.014142, 0.43589, 0.661438, 0.866025, 0.968246, 0.994987, 1, 1, 0.866025],
         [.nan, .infinity, 70.705375, 2.064742, 1.133893, 0.57735, 0.258199, 0.100504, 0.0001, 0, 0.57735]),
        (.circularEaseOut, true,
         [0.133975, 0, 0, 0.005013, 0.031754, 0.133975, 0.338562, 0.56411, 0.985858, 1, .nan],
         [0.57735, 0, 0.0001, 0.100504, 0.258199, 0.57735, 1.133893, 2.064742, 70.705375, .infinity, .nan]),
        (.circularEaseInOut, false,
         [0.5, 0, 0, 0.010102, 0.066987, 0.5, 0.933013, 0.989898, 1, 1, 0.5],
         [.infinity, 0, 0.0002, 0.204124, 0.57735, .infinity, 0.57735, 0.204124, 0.0002, 0, .infinity]),
        (.circularEaseInOut, true,
         [0.5, 0, 0, 0.010102, 0.066987, 0.5, 0.933013, 0.989898, 1, 1, 0.5],
         [.infinity, 0, 0.0002, 0.204124, 0.57735, .infinity, 0.57735, 0.204124, 0.0002, 0, .infinity]),
        (.bezier(startControlPoint: UnitPoint(x: -0.5, y: 2), endControlPoint: UnitPoint(x: 1.5, y: -1)), false,
         [0, 0, 0.034156, 0.674801, 0.708111, 0.5, 0.291889, 0.325199, 0.965844, 1, 1],
         [.infinity, .infinity, 169.144938, 1.350721, -0.451367, -1, -0.451367, 1.350721, 169.144938, .infinity, .infinity]),
        (.bezier(startControlPoint: UnitPoint(x: -0.5, y: 2), endControlPoint: UnitPoint(x: 1.5, y: -1)), true,
         [0, 0, -0.00005, -0.044357, -0.080413, 0.5, 1.080413, 1.044357, 1.00005, 1, 1],
         [-0.5, -0.5, -0.4999, -0.379703, -0.059449, .infinity, -0.059449, -0.379703, -0.4999, -0.5, -0.5]),
        (.bezier(startControlPoint: UnitPoint(x: 0, y: -0.5), endControlPoint: UnitPoint(x: 1, y: 0.5)), false,
         [0, 0, -0.008513, -0.136193, -0.079769, 0.125, 0.420231, 0.663806, 0.991287, 1, 1],
         [-.infinity, -.infinity, -42.03333, 0.034056, 0.605069, 1, 1.394931, 1.965944, 44.03333, .infinity, .infinity]),
        (.bezier(startControlPoint: UnitPoint(x: 0, y: -0.5), endControlPoint: UnitPoint(x: 1, y: 0.5)), true,
         [0, 0, 0.000198, 0.180163, 0.413576, 0.721934, 0.924598, 0.987223, 1, 1, 1],
         [1, 1, 1.991811, 1.686924, 1.4324, 1.031091, 0.576087, 0.250349, 0.000267, 0, 0]),
        (.bezier(startControlPoint: UnitPoint(x: 0.2, y: 0.4), endControlPoint: UnitPoint(x: 0.6, y: 0.9)), false,
         [0, 0, 0.0002, 0.180422, 0.402507, 0.68897, 0.888803, 0.966908, 0.999975, 1, 1],
         [2, 2, 1.9995, 1.646305, 1.337043, 0.968269, 0.628531, 0.409585, 0.250167, 0.25, 0.25]),
        (.bezier(startControlPoint: UnitPoint(x: 0.2, y: 0.4), endControlPoint: UnitPoint(x: 0.6, y: 0.9)), true,
         [0, 0, 0.00005, 0.053045, 0.143697, 0.326487, 0.566077, 0.768183, 0.9996, 1, 1],
         [0.5, 0.5, 0.500063, 0.560289, 0.648829, 0.823381, 1.137506, 1.658477, 3.989371, 4, 4]),
    ]

    @Test(arguments: curves.indices) func curvesGoThroughTheSamePlaces(index: Int) {
        let (curve, isInverse, values, velocities) = Self.curves[index]
        let used = isInverse ? curve.inverse : curve
        func isSame(_ one: Double, _ other: Double) -> Bool {
            one == other || one.isNaN && other.isNaN || abs(one - other) <= max(2e-5, abs(other) * 0.003)
        }
        for (moment, (value, velocity)) in zip(Self.moments, zip(values, velocities)) {
            #expect(isSame(used.value(at: moment), value), "value at \(moment)")
            #expect(isSame(used.velocity(at: moment), velocity), "velocity at \(moment)")
        }
    }

    @Test func animationsSayWhatTheyAre() {
        let linear = "BezierAnimation(duration: 0.35, curve: (extension in SwiftUI):SwiftUI.UnitCurve.CubicSolver("
            + "ax: -2.0, bx: 3.0, cx: 0.0, ay: -2.0, by: 3.0, cy: 0.0))"
        #expect(Animation.linear.description == linear)
        #expect(Animation.linear.debugDescription == "AnyAnimator(SwiftUI.\(linear))")
        #expect(Animation.default.description == "DefaultAnimation()")
        #expect(Animation.spring(response: 0.3, dampingFraction: 0.7, blendDuration: 0.1).description
            == "FluidSpringAnimation(response: 0.3, dampingFraction: 0.7, blendDuration: 0.1)")
        #expect(Animation.timingCurve(.circularEaseIn, duration: 2).description
            == "UnitCurveAnimation(duration: 2.0, curve: SwiftUI.UnitCurve(function: (extension in SwiftUI):SwiftUI.UnitCurve.Function.circularEaseIn))")
        #expect(Animation.interpolatingSpring(mass: 1, stiffness: 2, damping: 3).description
            == "SpringAnimation(mass: 1.0, stiffness: 2.0, damping: 3.0, initialVelocity: SwiftUI._Velocity<Swift.Double>(valuePerSecond: 0.0))")
        #expect(Animation.default != .smooth && Animation.spring == .smooth && Animation.linear == .linear(duration: 0.35))
    }

    @Test func modifiedAnimationsDescribeTheirWrappers() {
        let linear = "BezierAnimation(duration: 0.35, curve: (extension in SwiftUI):SwiftUI.UnitCurve.CubicSolver("
            + "ax: -2.0, bx: 3.0, cx: 0.0, ay: -2.0, by: 3.0, cy: 0.0))"
        #expect(Animation.linear.delay(0.5).description
            == "InternalCustomAnimationModifiedContent<BezierAnimation, DelayAnimation>("
            + "_base: SwiftUI.CustomAnimationModifiedContent<SwiftUI.BezierAnimation, SwiftUI.DelayAnimation>("
            + "base: SwiftUI.\(linear), modifier: SwiftUI.DelayAnimation(delay: 0.5)))")
        #expect(Animation.linear.speed(2).description
            == "InternalCustomAnimationModifiedContent<BezierAnimation, SpeedAnimation>("
            + "_base: SwiftUI.CustomAnimationModifiedContent<SwiftUI.BezierAnimation, SwiftUI.SpeedAnimation>("
            + "base: SwiftUI.\(linear), modifier: SwiftUI.SpeedAnimation(speed: 2.0)))")
        #expect(Animation.linear.repeatCount(3).description
            == "InternalCustomAnimationModifiedContent<BezierAnimation, RepeatAnimation>("
            + "_base: SwiftUI.CustomAnimationModifiedContent<SwiftUI.BezierAnimation, SwiftUI.RepeatAnimation>("
            + "base: SwiftUI.\(linear), modifier: SwiftUI.RepeatAnimation(repeatCount: Optional(3), autoreverses: true)))")
        #expect(Animation.linear.repeatForever(autoreverses: false).description
            == "InternalCustomAnimationModifiedContent<BezierAnimation, RepeatAnimation>("
            + "_base: SwiftUI.CustomAnimationModifiedContent<SwiftUI.BezierAnimation, SwiftUI.RepeatAnimation>("
            + "base: SwiftUI.\(linear), modifier: SwiftUI.RepeatAnimation(repeatCount: nil, autoreverses: false)))")
        #expect(Animation.linear.delay(0.5).speed(2).description
            == "InternalCustomAnimationModifiedContent<InternalCustomAnimationModifiedContent<BezierAnimation, DelayAnimation>, SpeedAnimation>("
            + "_base: SwiftUI.CustomAnimationModifiedContent<SwiftUI.InternalCustomAnimationModifiedContent<SwiftUI.BezierAnimation, SwiftUI.DelayAnimation>, SwiftUI.SpeedAnimation>("
            + "base: SwiftUI.InternalCustomAnimationModifiedContent<SwiftUI.BezierAnimation, SwiftUI.DelayAnimation>("
            + "_base: SwiftUI.CustomAnimationModifiedContent<SwiftUI.BezierAnimation, SwiftUI.DelayAnimation>("
            + "base: SwiftUI.\(linear), modifier: SwiftUI.DelayAnimation(delay: 0.5))), modifier: SwiftUI.SpeedAnimation(speed: 2.0)))")
    }

    @Test func onlyFluidSpringsTakeOverFromTheOneBefore() {
        var context = AnimationContext<Double>()
        #expect(Animation.spring.shouldMerge(previous: .bouncy, value: 1, time: 0.1, context: &context))
        #expect(!Animation.interpolatingSpring.shouldMerge(previous: .interpolatingSpring, value: 1, time: 0.1, context: &context))
    }

    @Test(arguments: [
        (Color.red, "red"), (.clear, "clear"), (.accentColor, "AccentColorProvider()"), (.red.opacity(0.3), "30% red"),
        (.primary.opacity(0.5), "50% primary"), (Color(red: 0.2, green: 0.4, blue: 0.6), "#336699FF"),
        (Color(red: 0.2, green: 0.4, blue: 0.6, opacity: 0.5), "#33669980"), (Color(white: 0.5), "#808080FF"),
        (Color(.displayP3, red: 0.2, green: 0.4, blue: 0.6), "DisplayP3(red: 0.2, green: 0.4, blue: 0.6, opacity: 1.0)"),
        (Color(.sRGBLinear, red: 0.2, green: 0.4, blue: 0.6), "#7CAACBFF"),
    ]) func colorsSayWhatTheyAre(color: Color, text: String) {
        #expect(color.description == text)
    }

    @Test func colorOpacityWrappersStackInDescriptionAndEquality() {
        let mixed = Color(red: 0.2, green: 0.4, blue: 0.6)
        #expect(Color.red.opacity(0.3).opacity(0.5).description == "50% 30% red")
        #expect(mixed.opacity(0.5).description == "50% #336699FF")
        #expect(Color.red.opacity(0.0).description == "0% red")
        #expect(Color.clear.opacity(0.5).description == "50% clear")
        #expect(Color(.displayP3, red: 0.2, green: 0.4, blue: 0.6).opacity(0.5).description
            == "50% DisplayP3(red: 0.2, green: 0.4, blue: 0.6, opacity: 1.0)")
        #expect(mixed.opacity(0.5) != Color(red: 0.2, green: 0.4, blue: 0.6, opacity: 0.5))
        #expect(Color.red.opacity(0.3).opacity(0.5) != Color.red.opacity(0.15))
        #expect(Color.red.opacity(1.0) != Color.red)
    }

    @Test func resolvedColorsKeepLinearLight() {
        #expect(Color.Resolved(red: 0.3, green: 0.3, blue: 0.3, opacity: 0.3).description == "#4C4C4C4D")
        #expect(Color.Resolved(red: 0.7, green: 0.7, blue: 0.7, opacity: 0.7).description == "#B3B3B3B3")
        #expect(Color.Resolved(red: 1.2, green: -0.2, blue: 0.5, opacity: 2).description == "#132FFFFFFCE801FE")
        #expect(Color.Resolved(colorSpace: .displayP3, red: 0.412, green: 0.508, blue: 0.69, opacity: 0.748).description == "#6382B4BF")
        let color = Color.Resolved(red: 0.5, green: 0.25, blue: 0.75, opacity: 0.5)
        let data = color.animatableData
        let parts = [data.first, data.second.first, data.second.second.first, data.second.second.second]
        #expect(zip(parts, [33.420822, 32.92084, 45.629627, 64]).allSatisfy { abs($0 - $1) < 0.0001 }, "\(parts)")
        var other = Color.Resolved(red: 0, green: 0, blue: 0)
        other.animatableData = data
        #expect(abs(other.red - 0.5) < 0.0001 && abs(other.green - 0.25) < 0.0001 && abs(other.blue - 0.75) < 0.0001)
        #expect(other.opacity == 0.5)
    }

    @Test func anglesAreWeighedForSprings() {
        var angle = Angle(degrees: 90)
        #expect(abs(angle.animatableData - 201.06192982974676) < 1e-9)
        angle.animatableData = 128
        #expect(angle == Angle(radians: 1))
    }

    @Test func theEnvironmentSaysWhatWasSet() {
        var values = EnvironmentValues()
        #expect(values.description == "[]")
        values.lineLimit = 3
        #expect(values.description == "[EnvironmentPropertyKey<LineLimitKey> = Optional(3)]")
    }
}
