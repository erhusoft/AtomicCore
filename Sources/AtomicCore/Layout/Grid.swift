import AtomicGraph

/// A container view that arranges other views in a two-dimensional grid (`SwiftUI.Grid`).
public struct Grid<Content: View>: View {
    public typealias Body = Never

    public let alignment: Alignment
    public let horizontalSpacing: Double?
    public let verticalSpacing: Double?
    public let content: Content

    public init(
        alignment: Alignment = .center,
        horizontalSpacing: Double? = nil,
        verticalSpacing: Double? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.alignment = alignment
        self.horizontalSpacing = horizontalSpacing
        self.verticalSpacing = verticalSpacing
        self.content = content()
    }

    public var body: Never {
        fatalError("Grid.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<Grid<Content>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let contentOutputs = Content._makeView(
            view: _GraphValue(value: inputs.owner.apply { Attribute(GridContentRule(grid: view.value)) }),
            inputs: inputs
        )

        var outputs = contentOutputs

        let childComputer = contentOutputs[LayoutOutputKey.self]
        outputs[LayoutOutputKey.self] = makeLayoutOutput(in: inputs.owner) {
            let child = childEngine(childComputer)
            return LayoutEngineBox { proposal in child.size(proposal) }
        }
        return outputs
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<Grid<Content>>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}

private struct GridContentRule<Content: View>: Rule {
    let grid: Attribute<Grid<Content>>

    var value: Content {
        grid.value.content
    }
}
