import SwiftAttributeGraph

/// A container that presents a single row of views within a grid (`SwiftUI.GridRow`).
public struct GridRow<Content: View>: View {
    public typealias Body = Never

    public let alignment: VerticalAlignment?
    public let content: Content

    public init(
        alignment: VerticalAlignment? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.alignment = alignment
        self.content = content()
    }

    public var body: Never {
        fatalError("GridRow.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<GridRow<Content>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let contentOutputs = Content._makeView(
            view: _GraphValue(value: inputs.owner.graph.makeRule(GridRowContentRule(row: view.value))),
            inputs: inputs
        )

        var outputs = contentOutputs
        let graph = inputs.owner.graph

        let childComputer = contentOutputs[LayoutOutputKey.self]
        let childEngine = childComputer.map { graph.value(of: $0).engine } ?? LayoutEngineBox { _ in LayoutSize(width: 0, height: 0) }

        // GridRow acts horizontally across its row elements
        let engine = LayoutEngineBox { proposal in
            childEngine.size(proposal)
        }
        let computer = graph.makeInput(LayoutComputer(engine: engine, generation: 1))
        outputs[LayoutOutputKey.self] = computer
        return outputs
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<GridRow<Content>>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}

private struct GridRowContentRule<Content: View>: Rule {
    let row: Attribute<GridRow<Content>>

    var value: Content {
        row.value.content
    }
}
