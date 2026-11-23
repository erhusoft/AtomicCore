import SwiftAttributeGraph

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
        var outputs = _ViewOutputs()
        let graph = inputs.owner.graph

        let engine = LayoutEngineBox { proposal in
            LayoutSize(width: proposal.width ?? 10, height: proposal.height ?? 10)
        }
        outputs[LayoutOutputKey.self] = graph.makeInput(LayoutComputer(engine: engine, generation: 1))
        return outputs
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
        let graph = inputs.owner.graph

        let engine = LayoutEngineBox { proposal in
            LayoutSize(width: proposal.width ?? 10, height: proposal.height ?? 10)
        }
        outputs[LayoutOutputKey.self] = graph.makeInput(LayoutComputer(engine: engine, generation: 1))
        return outputs
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<AngularGradient>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}
