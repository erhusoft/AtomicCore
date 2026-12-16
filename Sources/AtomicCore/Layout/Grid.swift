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
        let grid = view.value
        var childInputs = inputs
        childInputs.base = GraphInputs(
            time: inputs.base.time,
            environment: inputs.owner.apply {
                Attribute(ChildEnvironment(parent: inputs.base.environment) { environment in
                    environment.gridColumnSpacing = grid.value.horizontalSpacing ?? 8
                })
            },
            transaction: inputs.base.transaction,
            host: inputs.base.host
        )
        let content = inputs.owner.apply { Attribute(GridContentRule(grid: grid)) }
        return Content._makeView(
            view: _GraphValue(value: content),
            inputs: childInputs.arranged(.column(spacing: { grid.value.verticalSpacing ?? 8 },
                                               alignment: { grid.value.alignment.horizontal }))
        )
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

private struct GridColumnSpacingKey: EnvironmentKey {
    static let defaultValue = 8.0
}

extension EnvironmentValues {
    /// The gap between the cells of a row, set by the enclosing grid.
    var gridColumnSpacing: Double {
        get { self[GridColumnSpacingKey.self] }
        set { self[GridColumnSpacingKey.self] = newValue }
    }
}
