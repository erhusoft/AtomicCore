import AtomicGraph

/// A container that presents a single row of views within a grid (`SwiftUI.GridRow`).
public struct GridRow<Content: View>: _RemoveGlobalActorIsolation, View {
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
        let content = _GraphValue(value: inputs.owner.apply { Attribute(GridRowContentRule(row: row)) })
        // Anywhere but in a grid it is as if its views were written there.
        guard case .grid? = inputs.arrangement else { return Content._makeView(view: content, inputs: inputs) }
        // A GridRow keeps its own layout container id (so its cells stay in the row) while sharing the enclosing
        // Grid's lifecycle container, so modifiers on GridRow hear of their cells like a Group [O: AtomicUI/Probes, `nesting`].
        var rowInputs = inputs.arranged(.gridRow(alignment: { row.value.alignment }))
        if let enclosing = inputs.container, let layout = rowInputs.container?.layout {
            rowInputs.container = LifecycleContainer(
                order: enclosing.order, layout: layout, scope: enclosing.scope,
                written: enclosing.written, slot: enclosing.slot, group: enclosing.group)
        }
        var outputs = Content._makeView(view: content, inputs: rowInputs)
        // A row with a single view still is a row, with one cell.
        let child = outputs[LayoutOutputKey.self]
        setNode(makeLayoutOutput(in: inputs.owner) {
            let node = childEngine(child)
            return node.gridCells != nil ? node : .gridRow([node], alignment: row.value.alignment)
        }, in: &outputs, owner: inputs.owner)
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
