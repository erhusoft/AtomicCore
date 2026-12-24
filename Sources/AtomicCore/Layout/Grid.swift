import Foundation
import AtomicGraph

/// A container view that arranges other views in a two-dimensional grid (`SwiftUI.Grid`).
public struct Grid<Content: View>: _RemoveGlobalActorIsolation, View {
    public typealias Body = Never

    public let alignment: Alignment
    public let horizontalSpacing: CGFloat?
    public let verticalSpacing: CGFloat?
    public let content: Content

    public init(
        alignment: Alignment = .center,
        horizontalSpacing: CGFloat? = nil,
        verticalSpacing: CGFloat? = nil,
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
        let content = inputs.owner.apply { Attribute(GridContentRule(grid: grid)) }
        var outputs = Content._makeView(
            view: _GraphValue(value: content),
            inputs: inputs.arranged(.grid(
                spacing: { grid.value.verticalSpacing },
                columnSpacing: { grid.value.horizontalSpacing },
                alignment: { grid.value.alignment }))
        )
        // A grid inside another keeps its own columns.
        wrapNode(&outputs, owner: inputs.owner, isContainer: true) { child in
            // One with a single row still is a grid.
            let child = child.gridRows != nil ? child : StackNode.engine(children: [child], arrangement: .grid(
                spacing: { grid.value.verticalSpacing }, columnSpacing: { grid.value.horizontalSpacing },
                alignment: { grid.value.alignment }))
            return LayoutEngineBox(priority: child.priority, measure: { child.size($0) }, draw: { child.items(in: $0) })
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
