import SwiftAttributeGraph

/// A view that arranges its children in a line that grows horizontally, creating items only as needed (`SwiftUI.LazyHStack`).
public struct LazyHStack<Content: View>: View {
    public typealias Body = Never

    public let alignment: VerticalAlignment
    public let spacing: Double?
    public let pinnedViews: PinnedScrollableViews
    public let content: Content

    public init(
        alignment: VerticalAlignment = .center,
        spacing: Double? = nil,
        pinnedViews: PinnedScrollableViews = .init(),
        @ViewBuilder content: () -> Content
    ) {
        self.alignment = alignment
        self.spacing = spacing
        self.pinnedViews = pinnedViews
        self.content = content()
    }

    public var body: Never {
        fatalError("LazyHStack.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<LazyHStack<Content>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let contentOutputs = Content._makeView(
            view: _GraphValue(value: inputs.owner.graph.makeRule(LazyHStackContentRule(stack: view.value))),
            inputs: inputs
        )

        var outputs = contentOutputs
        let graph = inputs.owner.graph

        let childComputer = contentOutputs[LayoutOutputKey.self]
        let childEngine = childComputer.map { graph.value(of: $0).engine } ?? LayoutEngineBox { _ in LayoutSize(width: 0, height: 0) }

        let s = graph.value(of: view.value).spacing ?? 8
        let engine = StackLayout.horizontal(children: [childEngine], spacing: s)
        let computer = graph.makeInput(LayoutComputer(engine: engine, generation: 1))
        outputs[LayoutOutputKey.self] = computer
        return outputs
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<LazyHStack<Content>>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}

private struct LazyHStackContentRule<Content: View>: Rule {
    let stack: Attribute<LazyHStack<Content>>

    var value: Content {
        stack.value.content
    }
}
