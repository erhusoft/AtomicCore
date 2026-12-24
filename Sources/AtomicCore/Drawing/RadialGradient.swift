import AtomicGraph

/// A radial color gradient (`SwiftUI.RadialGradient`).
public struct RadialGradient: _RemoveGlobalActorIsolation, View, ShapeStyle, Equatable, Sendable {
    public typealias Body = Never

    public let gradient: Gradient
    public let center: UnitPoint
    public let startRadius: Double
    public let endRadius: Double

    public init(gradient: Gradient, center: UnitPoint, startRadius: Double, endRadius: Double) {
        self.gradient = gradient
        self.center = center
        self.startRadius = startRadius
        self.endRadius = endRadius
    }

    public init(colors: [Color], center: UnitPoint, startRadius: Double, endRadius: Double) {
        self.gradient = Gradient(colors: colors)
        self.center = center
        self.startRadius = startRadius
        self.endRadius = endRadius
    }

    public init(stops: [Gradient.Stop], center: UnitPoint, startRadius: Double, endRadius: Double) {
        self.init(gradient: Gradient(stops: stops), center: center, startRadius: startRadius, endRadius: endRadius)
    }

    public var body: Never {
        fatalError("RadialGradient.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<RadialGradient>,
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
                        content: .radialGradient(centerX: gradient.center.x, centerY: gradient.center.y,
                            startRadius: gradient.startRadius, endRadius: gradient.endRadius, stops: gradient.gradient.stops)
                            .mappingStops { Gradient.resolved($0, in: values, colorSpace: gradient.gradient.space) })]
                })
        }
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<RadialGradient>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}

/// An angular color gradient (`SwiftUI.AngularGradient`): its colors turn around a center, clockwise from
/// `startAngle` to `endAngle`, where 0 points to the trailing edge.
public struct AngularGradient: _RemoveGlobalActorIsolation, View, ShapeStyle, Equatable, Sendable {
    public typealias Body = Never

    public let gradient: Gradient
    public let center: UnitPoint
    public let startAngle: Angle
    public let endAngle: Angle

    public init(gradient: Gradient, center: UnitPoint, startAngle: Angle = .zero, endAngle: Angle = .zero) {
        self.gradient = gradient
        self.center = center
        self.startAngle = startAngle
        // Equal angles mean a whole turn.
        self.endAngle = endAngle == startAngle ? Angle(radians: startAngle.radians + 2 * .pi) : endAngle
    }

    public init(colors: [Color], center: UnitPoint, startAngle: Angle = .zero, endAngle: Angle = .zero) {
        self.init(gradient: Gradient(colors: colors), center: center, startAngle: startAngle, endAngle: endAngle)
    }

    public init(stops: [Gradient.Stop], center: UnitPoint, startAngle: Angle = .zero, endAngle: Angle = .zero) {
        self.init(gradient: Gradient(stops: stops), center: center, startAngle: startAngle, endAngle: endAngle)
    }

    /// A whole turn that starts at `angle`.
    public init(gradient: Gradient, center: UnitPoint, angle: Angle = .zero) {
        self.init(gradient: gradient, center: center, startAngle: angle,
                  endAngle: Angle(radians: angle.radians + 2 * .pi))
    }

    public init(colors: [Color], center: UnitPoint, angle: Angle = .zero) {
        self.init(gradient: Gradient(colors: colors), center: center, angle: angle)
    }

    public init(stops: [Gradient.Stop], center: UnitPoint, angle: Angle = .zero) {
        self.init(gradient: Gradient(stops: stops), center: center, angle: angle)
    }

    public var body: Never {
        fatalError("AngularGradient.body cannot be evaluated directly")
    }

    /// The gradient as a turn that starts at `startAngle`. The colors span the part of the turn up to `endAngle`;
    /// half of what is left has the last color, and the other half the first one.
    var displayListContent: DisplayListContent {
        let span = Swift.min(Swift.max((endAngle.radians - startAngle.radians) / (2 * .pi), 0), 1)
        var stops = gradient.stops.map { Gradient.Stop(color: $0.color, location: $0.location * span) }
        if span < 1, let first = stops.first, let last = stops.last {
            let middle = (span + 1) / 2
            stops.append(Gradient.Stop(color: last.color, location: middle))
            stops.append(Gradient.Stop(color: first.color, location: middle))
            stops.append(Gradient.Stop(color: first.color, location: 1))
        }
        return .conicGradient(centerX: center.x, centerY: center.y, angle: startAngle.radians, stops: stops)
    }

    nonisolated public static func _makeView(
        view: _GraphValue<AngularGradient>,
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
                                     content: gradient.displayListContent.mappingStops { Gradient.resolved($0, in: values, colorSpace: gradient.gradient.space) })]
                })
        }
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<AngularGradient>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}
