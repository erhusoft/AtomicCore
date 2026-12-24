import Foundation
import AtomicGraph

// MARK: - UnitCurve

/// A function from 0 to 1 that shapes how an animation or keyframe moves over its time (`SwiftUI.UnitCurve`).
public struct UnitCurve: Hashable, Sendable {
    private enum Function: Hashable, Sendable {
        case linear
        case circularEaseIn
        case circularEaseOut
        case circularEaseInOut
        case bezier(startControlPoint: UnitPoint, endControlPoint: UnitPoint)
    }

    private let function: Function

    private init(_ function: Function) {
        self.function = function
    }

    public static let linear = UnitCurve(.linear)
    public static let easeInOut = bezier(startControlPoint: .init(x: 0.42, y: 0), endControlPoint: .init(x: 0.58, y: 1))
    @available(*, deprecated, message: "Use easeInOut instead")
    public static let easeInEaseOut = easeInOut
    public static let easeIn = bezier(startControlPoint: .init(x: 0.42, y: 0), endControlPoint: .init(x: 1, y: 1))
    public static let easeOut = bezier(startControlPoint: .init(x: 0, y: 0), endControlPoint: .init(x: 0.58, y: 1))
    /// Starts slowly and speeds up along a quarter circle.
    public static let circularEaseIn = UnitCurve(.circularEaseIn)
    /// Starts fast and slows down along a quarter circle.
    public static let circularEaseOut = UnitCurve(.circularEaseOut)
    /// Circular at both ends.
    public static let circularEaseInOut = UnitCurve(.circularEaseInOut)

    /// A cubic Bézier curve from (0, 0) to (1, 1) with the two control points. Their x is kept from 0 to 1.
    public static func bezier(startControlPoint: UnitPoint, endControlPoint: UnitPoint) -> UnitCurve {
        UnitCurve(.bezier(startControlPoint: startControlPoint, endControlPoint: endControlPoint))
    }

    /// The curve with progress and value the other way round. As in SwiftUI, `circularEaseInOut` gives itself.
    public var inverse: UnitCurve {
        switch function {
        case .linear, .circularEaseInOut: self
        case .circularEaseIn: .circularEaseOut
        case .circularEaseOut: .circularEaseIn
        case let .bezier(start, end):
            .bezier(startControlPoint: UnitPoint(x: start.y, y: start.x), endControlPoint: UnitPoint(x: end.y, y: end.x))
        }
    }

    /// The value at `progress`, from 0 to 1.
    public func value(at progress: Double) -> Double {
        switch function {
        case .linear: return progress
        case .circularEaseIn: return 1 - (1 - progress * progress).squareRoot()
        case .circularEaseOut: return (1 - (1 - progress) * (1 - progress)).squareRoot()
        case .circularEaseInOut:
            let turn = progress < 0.5 ? 2 * progress : 2 - 2 * progress
            let height = (1 - turn * turn).squareRoot()
            return (progress < 0.5 ? 1 - height : 1 + height) / 2
        case let .bezier(start, end):
            return progress <= 0 ? 0 : progress >= 1 ? 1 : CubicSolver(start, end).value(at: progress)
        }
    }

    /// How fast the value changes at `progress`.
    public func velocity(at progress: Double) -> Double {
        switch function {
        case .linear: return 1
        case .circularEaseIn: return Self.circleSlope(progress)
        case .circularEaseOut: return Self.circleSlope(1 - progress)
        case .circularEaseInOut:
            return Self.circleSlope(progress < 0.5 ? 2 * progress : 2 - 2 * progress)
        case let .bezier(start, end):
            return CubicSolver(start, end).velocity(at: min(1, max(0, progress)))
        }
    }

    private static func circleSlope(_ x: Double) -> Double { 1 / (1 / (x * x) - 1).squareRoot() }

    /// The polynomials of a Bézier curve from (0, 0) to (1, 1), whose x never goes back.
    struct CubicSolver {
        let ax, bx, cx, ay, by, cy: Double

        init(_ start: UnitPoint, _ end: UnitPoint) {
            let (x1, x2) = (min(1, max(0, Double(start.x))), min(1, max(0, Double(end.x))))
            let (y1, y2) = (Double(start.y), Double(end.y))
            cx = 3 * x1
            bx = 3 * (x2 - x1) - cx
            ax = 1 - cx - bx
            cy = 3 * y1
            by = 3 * (y2 - y1) - cy
            ay = 1 - cy - by
        }

        func value(at x: Double) -> Double {
            let t = parameter(at: x)
            return ((ay * t + by) * t + cy) * t
        }

        func velocity(at x: Double) -> Double {
            let t = parameter(at: x)
            let dx = (3 * ax * t + 2 * bx) * t + cx
            let dy = (3 * ay * t + 2 * by) * t + cy
            return dx == 0 && dy == 0 ? 1 : dy / dx
        }

        /// Where along the curve its x is `x`.
        private func parameter(at x: Double) -> Double {
            guard x > 0, x < 1 else { return x }
            func error(_ t: Double) -> Double { ((ax * t + bx) * t + cx) * t - x }
            // Following the slope gets there in a few steps, unless it is almost flat.
            var t = x
            for _ in 0..<8 {
                let miss = error(t)
                if abs(miss) < 1e-9 { return t }
                let slope = (3 * ax * t + 2 * bx) * t + cx
                guard abs(slope) > 1e-6 else { break }
                t -= miss / slope
            }
            var (low, high) = (0.0, 1.0)
            for _ in 0..<60 {
                t = (low + high) / 2
                if error(t) < 0 { low = t } else { high = t }
            }
            return t
        }

        var description: String {
            "(extension in SwiftUI):SwiftUI.UnitCurve.CubicSolver(ax: \(ax), bx: \(bx), cx: \(cx), ay: \(ay), by: \(by), cy: \(cy))"
        }
    }

    /// How SwiftUI writes it inside an animation.
    var functionDescription: String {
        "SwiftUI.UnitCurve(function: (extension in SwiftUI):SwiftUI.UnitCurve.Function.\(function))"
    }
}

// MARK: - _AlignmentLayout

/// An internal layout engine positioning subviews using an alignment guide.
public struct _AlignmentLayout: Layout, Equatable, Sendable {
    public var alignment: Alignment

    public init(alignment: Alignment = .center) {
        self.alignment = alignment
    }

    public func sizeThatFits(proposal: ProposedLayoutSize, subviews: LayoutSubviews, cache: inout ()) -> LayoutSize {
        guard let first = subviews.first else {
            return proposal.replacingUnspecifiedDimensions()
        }
        return first.sizeThatFits(proposal)
    }

    public func placeSubviews(in bounds: LayoutRect, proposal: ProposedLayoutSize, subviews: LayoutSubviews, cache: inout ()) {
        guard let first = subviews.first else { return }
        let size = first.sizeThatFits(proposal)
        let origin = LayoutPoint(
            x: bounds.origin.x + (bounds.size.width - size.width) * 0.5,
            y: bounds.origin.y + (bounds.size.height - size.height) * 0.5
        )
        first.place(at: origin, proposal: proposal)
    }
}

// MARK: - _AllowsHitTestingModifier

/// A view modifier controlling whether hit testing is enabled for the view.
public struct _AllowsHitTestingModifier: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    public let allowsHitTesting: Bool

    public init(allowsHitTesting: Bool) {
        self.allowsHitTesting = allowsHitTesting
    }

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        wrapNode(&outputs, in: inputs) { child in
            guard !modifier.value.value.allowsHitTesting else { return child }
            let identity = UInt64(modifier.value.id.rawValue)
            return child.redrawing { frame in
                // What is drawn inside is nowhere for the pointer.
                var nowhere = hitItem(HitRegion(id: identity, kind: .contentShape), frame: frame, identity: displayIdentity(identity))
                nowhere.allowsHitTesting = false
                return inside(nowhere, child.items(in: frame).map { item in
                    guard case .hitRegion = item.content else { return item }
                    var passthrough = item
                    passthrough.allowsHitTesting = false
                    return passthrough
                })
            }
        }
        return outputs
    }
}

nonisolated extension View {
    /// Configures whether user interactions and hit testing are allowed on this view.
    public func allowsHitTesting(_ enabled: Bool) -> ModifiedContent<Self, _AllowsHitTestingModifier> {
        modifier(_AllowsHitTestingModifier(allowsHitTesting: enabled))
    }
}

// MARK: - _AlphaThresholdEffect

/// A visual effect that applies a color when alpha exceeds a threshold.
public struct _AlphaThresholdEffect: Equatable, Sendable {
    public var threshold: Double
    public var color: Color

    public init(threshold: Double, color: Color) {
        self.threshold = threshold
        self.color = color
    }
}
