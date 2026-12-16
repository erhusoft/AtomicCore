import AtomicGraph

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
        let environment = inputs.base.environment
        let row = view.value
        let content = inputs.owner.apply { Attribute(GridRowContentRule(row: row)) }
        return Content._makeView(
            view: _GraphValue(value: content),
            inputs: inputs.arranged(.row(spacing: { environment.value.gridColumnSpacing },
                                          alignment: { row.value.alignment ?? .center }))
        )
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
