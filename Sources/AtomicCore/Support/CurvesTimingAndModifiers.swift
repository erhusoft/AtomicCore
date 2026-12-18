import Foundation
import AtomicGraph

// MARK: - UnitCurve

/// A curve that maps an input value in the range [0, 1] to an output value.
public struct UnitCurve: Equatable, Hashable, Sendable {
    private enum Kind: Equatable, Hashable, Sendable {
        case linear
        case easeInOut
        case easeIn
        case easeOut
        case bezier(p1: LayoutPoint, p2: LayoutPoint)
    }

    private let kind: Kind

    private init(kind: Kind) {
        self.kind = kind
    }

    public static let linear = UnitCurve(kind: .linear)
    public static let easeInOut = UnitCurve(kind: .easeInOut)
    public static let easeIn = UnitCurve(kind: .easeIn)
    public static let easeOut = UnitCurve(kind: .easeOut)

    public static func bezier(startControlPoint: LayoutPoint, endControlPoint: LayoutPoint) -> UnitCurve {
        UnitCurve(kind: .bezier(p1: startControlPoint, p2: endControlPoint))
    }

    /// Evaluates the curve output for a normalized progress value `t` in [0, 1].
    public func value(at progress: Double) -> Double {
        let t = max(0.0, min(1.0, progress))
        switch kind {
        case .linear:
            return t
        case .easeInOut:
            // Smoothstep curve: 3t^2 - 2t^3
            return t * t * (3.0 - 2.0 * t)
        case .easeIn:
            return t * t
        case .easeOut:
            return t * (2.0 - t)
        case .bezier(let p1, let p2):
            // Approximate cubic bezier evaluation
            let invT = 1.0 - t
            return 3.0 * invT * invT * t * p1.y + 3.0 * invT * t * t * p2.y + t * t * t
        }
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
