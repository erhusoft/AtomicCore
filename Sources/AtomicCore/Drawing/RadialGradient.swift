import AtomicGraph

/// A radial color gradient (`SwiftUI.RadialGradient`).
public struct RadialGradient: View, ShapeStyle, Equatable, Sendable {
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

    public var body: Never {
        fatalError("RadialGradient.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<RadialGradient>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let source = view.value
        return makeNodeOutputs(in: inputs.owner) {
            let gradient = source.value
            return LayoutEngineBox(
                measure: { LayoutSize(width: $0.width ?? 10, height: $0.height ?? 10) },
                draw: { frame in
                    [DisplayListItem(frame: frame.origin, size: frame.size, version: DisplayVersion(value: 1),
                        identity: displayIdentity(source.id), payload: 5,
                        content: .radialGradient(centerX: gradient.center.x, centerY: gradient.center.y,
                            startRadius: gradient.startRadius, endRadius: gradient.endRadius, stops: gradient.gradient.stops))]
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

/// An angular color gradient (`SwiftUI.AngularGradient`).
public struct AngularGradient: View, ShapeStyle, Equatable, Sendable {
    public typealias Body = Never

    public let gradient: Gradient
    public let center: UnitPoint

    public init(gradient: Gradient, center: UnitPoint = .center) {
        self.gradient = gradient
        self.center = center
    }

    public init(colors: [Color], center: UnitPoint = .center) {
        self.gradient = Gradient(colors: colors)
        self.center = center
    }

    public var body: Never {
        fatalError("AngularGradient.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<AngularGradient>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        var outputs = _ViewOutputs()

        let engine = LayoutEngineBox { proposal in
            LayoutSize(width: proposal.width ?? 10, height: proposal.height ?? 10)
        }
        outputs[LayoutOutputKey.self] = inputs.owner.apply { Attribute(value: LayoutComputer(engine: engine, generation: 1)) }
        return outputs
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<AngularGradient>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}
