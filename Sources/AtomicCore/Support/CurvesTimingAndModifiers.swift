import Foundation
import AtomicGraph

// MARK: - UnitCurve

/// A function from 0 to 1 that shapes how an animation or keyframe moves over its time (`SwiftUI.UnitCurve`).
public struct UnitCurve: Equatable, Hashable, Sendable {
    private enum Kind: Equatable, Hashable, Sendable {
        case linear
        case bezier(LayoutPoint, LayoutPoint)
        case circularEaseIn
        case circularEaseOut
        case circularEaseInOut
        /// The curve whose values are the progress of another.
        indirect case inverse(UnitCurve)
    }

    private let kind: Kind

    private init(kind: Kind) {
        self.kind = kind
    }

    public static let linear = UnitCurve(kind: .linear)
    public static let easeInOut = bezier(startControlPoint: LayoutPoint(x: 0.42, y: 0), endControlPoint: LayoutPoint(x: 0.58, y: 1))
    public static let easeIn = bezier(startControlPoint: LayoutPoint(x: 0.42, y: 0), endControlPoint: LayoutPoint(x: 1, y: 1))
    public static let easeOut = bezier(startControlPoint: LayoutPoint(x: 0, y: 0), endControlPoint: LayoutPoint(x: 0.58, y: 1))
    /// Starts slowly and speeds up along a quarter circle.
    public static let circularEaseIn = UnitCurve(kind: .circularEaseIn)
    /// Starts fast and slows down along a quarter circle.
    public static let circularEaseOut = UnitCurve(kind: .circularEaseOut)
    /// Circular at both ends.
    public static let circularEaseInOut = UnitCurve(kind: .circularEaseInOut)

    /// A cubic Bézier curve from (0, 0) to (1, 1) with the two control points.
    public static func bezier(startControlPoint: LayoutPoint, endControlPoint: LayoutPoint) -> UnitCurve {
        UnitCurve(kind: .bezier(startControlPoint, endControlPoint))
    }

    /// The curve that gives back the progress for a value of this one.
    public var inverse: UnitCurve {
        if case .inverse(let curve) = kind { return curve }
        return UnitCurve(kind: .inverse(self))
    }

    /// The value at `progress`, from 0 to 1.
    public func value(at progress: Double) -> Double {
        let t = max(0.0, min(1.0, progress))
        if t == 0 || t == 1 { return t }
        switch kind {
        case .linear:
            return t
        case let .bezier(first, second):
            return Self.bezier(first.y, second.y, Self.parameter(forX: t, first.x, second.x))
        case .circularEaseIn:
            return 1 - (1 - t * t).squareRoot()
        case .circularEaseOut:
            return (1 - (1 - t) * (1 - t)).squareRoot()
        case .circularEaseInOut:
            return t < 0.5
                ? (1 - (1 - 4 * t * t).squareRoot()) / 2
                : ((1 - (2 * t - 2) * (2 * t - 2)).squareRoot() + 1) / 2
        case .inverse(let curve):
            // The values grow with the progress, so halving finds the progress for a value.
            var low = 0.0
            var high = 1.0
            for _ in 0..<60 {
                let middle = (low + high) / 2
                if curve.value(at: middle) < t { low = middle } else { high = middle }
            }
            return (low + high) / 2
        }
    }

    /// How fast the value changes at `progress`.
    public func velocity(at progress: Double) -> Double {
        let t = max(0.0, min(1.0, progress))
        let step = 1e-4
        let low = max(0, t - step)
        let high = min(1, t + step)
        return (value(at: high) - value(at: low)) / (high - low)
    }

    private static func bezier(_ first: Double, _ second: Double, _ t: Double) -> Double {
        let s = 1 - t
        return 3 * s * s * t * first + 3 * s * t * t * second + t * t * t
    }

    /// The parameter where the curve's x is `x`. x grows with the parameter, so halving converges.
    private static func parameter(forX x: Double, _ first: Double, _ second: Double) -> Double {
        var low = 0.0
        var high = 1.0
        for _ in 0..<60 {
            let middle = (low + high) / 2
            if bezier(first, second, middle) < x { low = middle } else { high = middle }
        }
        return (low + high) / 2
    }
}

// MARK: - TimeDataSource

/// A provider of regular clock ticks and elapsed time notifications.
public struct TimeDataSource: Equatable, Hashable, Sendable {
    public let interval: TimeInterval

    public init(interval: TimeInterval) {
        self.interval = interval
    }

    public static let system = TimeDataSource(interval: 1.0 / 60.0)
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
public struct _AllowsHitTestingModifier: ViewModifier, Equatable, Sendable {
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
        wrapNode(&outputs, owner: inputs.owner) { child in
            guard !modifier.value.value.allowsHitTesting else { return child }
            return child.redrawing { frame in
                child.items(in: frame).map { item in
                    guard case .hitRegion = item.content else { return item }
                    var passthrough = item
                    passthrough.allowsHitTesting = false
                    return passthrough
                }
            }
        }
        return outputs
    }
}

extension View {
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
