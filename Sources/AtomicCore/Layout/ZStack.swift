import AtomicGraph

/// A view that overlays its subviews, aligning them in both axes (`SwiftUI.ZStack` [O, DISENO-FRONTERA §1.4, FASE7 §1]).
public struct ZStack<Content: View>: View {
    public typealias Body = Never

    public var alignment: Alignment
    public var content: Content

    public init(
        alignment: Alignment = .center,
        @ViewBuilder content: () -> Content
    ) {
        self.alignment = alignment
        self.content = content()
    }

    public var body: Never {
        fatalError("ZStack.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<ZStack<Content>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let container = view.value
        var contentOutputs = Content._makeView(
            view: view[\.content],
            inputs: inputs.arranged(.layers(alignment: { container.value.alignment }))
        )
        let childComputer = contentOutputs[LayoutOutputKey.self]
        contentOutputs[LayoutOutputKey.self] = makeLayoutOutput(in: inputs.owner) {
            let child = childEngine(childComputer)
            return LayoutEngineBox { proposal in child.size(proposal) }
        }
        return contentOutputs
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<ZStack<Content>>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        Content._makeViewList(
            view: view[\.content],
            inputs: inputs
        )
    }
}
