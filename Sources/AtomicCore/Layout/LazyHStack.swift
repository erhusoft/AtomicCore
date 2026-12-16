import AtomicGraph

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
            view: _GraphValue(value: inputs.owner.apply { Attribute(LazyHStackContentRule(stack: view.value)) }),
            inputs: inputs.arranged(.row(spacing: { view.value.value.spacing ?? 8 }, alignment: { view.value.value.alignment }))
        )

        var outputs = contentOutputs

        let childComputer = contentOutputs[LayoutOutputKey.self]
        let container = view.value
        outputs[LayoutOutputKey.self] = makeLayoutOutput(in: inputs.owner) {
            StackLayout.horizontal(children: [childEngine(childComputer)], spacing: container.value.spacing ?? 8)
        }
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
