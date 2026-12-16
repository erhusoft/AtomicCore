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
        let row = view.value
        let content = inputs.owner.apply { Attribute(GridRowContentRule(row: row)) }
        var outputs = Content._makeView(
            view: _GraphValue(value: content),
            inputs: inputs.arranged(.gridRow(spacing: { 8 }, alignment: { row.value.alignment }))
        )
        // A row with a single view still is a row, with one cell.
        wrapNode(&outputs, owner: inputs.owner) { child in
            guard child.gridCells == nil else { return child }
            let single = LayoutEngineBox(
                priority: child.priority, measure: { child.size($0) }, draw: { child.items(in: $0) })
            single.gridCells = [child]
            single.gridRowAlignment = row.value.alignment
            return single
        }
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
