import AtomicGraph
import Foundation
#if canImport(CoreFoundation)
import CoreFoundation
#endif

/// A color gradient represented as an array of color stops (`SwiftUI.Gradient`).
public struct Gradient: Equatable, Hashable, Sendable {
    /// One color stop in a gradient (`SwiftUI.Gradient.Stop`).
    public struct Stop: Equatable, Hashable, Sendable {
        public var color: Color
        public var location: Double

        public init(color: Color, location: Double) {
            self.color = color
            self.location = location
        }
    }

    public var stops: [Stop]
    /// How the colors between the stops are found, when the gradient was made for another space.
    var space = ColorSpace.perceptual

    public init(stops: [Stop]) {
        self.stops = stops
    }

    public init(colors: [Color]) {
        guard !colors.isEmpty else {
            self.stops = []
            return
        }
        if colors.count == 1 {
            self.stops = [Stop(color: colors[0], location: 0)]
            return
        }
        let step = 1.0 / Double(colors.count - 1)
        self.stops = colors.enumerated().map { index, color in
            Stop(color: color, location: Double(index) * step)
        }
    }
}

/// A linear color gradient (`SwiftUI.LinearGradient`).
public struct LinearGradient: _RemoveGlobalActorIsolation, View, ShapeStyle, Equatable, Sendable {
    public typealias Body = Never

    public let gradient: Gradient
    public let startPoint: UnitPoint
    public let endPoint: UnitPoint

    public init(gradient: Gradient, startPoint: UnitPoint, endPoint: UnitPoint) {
        self.gradient = gradient
        self.startPoint = startPoint
        self.endPoint = endPoint
    }

    public init(colors: [Color], startPoint: UnitPoint, endPoint: UnitPoint) {
        self.gradient = Gradient(colors: colors)
        self.startPoint = startPoint
        self.endPoint = endPoint
    }

    public init(stops: [Gradient.Stop], startPoint: UnitPoint, endPoint: UnitPoint) {
        self.init(gradient: Gradient(stops: stops), startPoint: startPoint, endPoint: endPoint)
    }

    public var body: Never {
        fatalError("LinearGradient.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<LinearGradient>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let source = view.value
        let environment = inputs.base.environment
        return makeNodeOutputs(in: inputs.owner) {
            let gradient = source.value
            let values = environment.value
            return LayoutEngineBox(
                measure: { LayoutSize(width: $0.width ?? 10, height: $0.height ?? 10) },
                draw: { frame in
                    [DisplayListItem(frame: frame.origin, size: frame.size, version: DisplayVersion(value: 1),
                        identity: displayIdentity(source.id), payload: 5,
                        content: .linearGradient(startX: gradient.startPoint.x, startY: gradient.startPoint.y,
                            endX: gradient.endPoint.x, endY: gradient.endPoint.y,
                            stopCount: gradient.gradient.stops.count, stops: gradient.gradient.stops)
                            .mappingStops { Gradient.resolved($0, in: values, colorSpace: gradient.gradient.space) })]
                })
        }
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<LinearGradient>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}

/// A normalized 2D point in the unit square (`SwiftUI.UnitPoint`).
public struct UnitPoint: Equatable, Hashable, Sendable, Animatable {
    public var x: Double
    public var y: Double

    public typealias AnimatableData = AnimatablePair<CGFloat, CGFloat>

    public var animatableData: AnimatableData {
        get { AnimatablePair(first: CGFloat(x), second: CGFloat(y)) }
        set { x = Double(newValue.first); y = Double(newValue.second) }
    }

    public init() {
        self.init(x: 0, y: 0)
    }

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public static let zero = UnitPoint(x: 0, y: 0)
    public static let center = UnitPoint(x: 0.5, y: 0.5)
    public static let leading = UnitPoint(x: 0, y: 0.5)
    public static let trailing = UnitPoint(x: 1, y: 0.5)
    public static let top = UnitPoint(x: 0.5, y: 0)
    public static let bottom = UnitPoint(x: 0.5, y: 1)
    public static let topLeading = UnitPoint(x: 0, y: 0)
    public static let topTrailing = UnitPoint(x: 1, y: 0)
    public static let bottomLeading = UnitPoint(x: 0, y: 1)
    public static let bottomTrailing = UnitPoint(x: 1, y: 1)
}
