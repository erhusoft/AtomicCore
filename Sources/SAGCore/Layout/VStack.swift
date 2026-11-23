import SwiftAttributeGraph

/// A view that arranges its subviews in a vertical line (`SwiftUI.VStack` [O, DISENO-FRONTERA §1.4, FASE7 §1]).
public struct VStack<Content: View>: View {
    public typealias Body = Never

    public var alignment: HorizontalAlignment
    public var spacing: Double?
    public var content: Content

    public init(
        alignment: HorizontalAlignment = .center,
        spacing: Double? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.alignment = alignment
        self.spacing = spacing
        self.content = content()
    }

    public var body: Never {
        fatalError("VStack.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<VStack<Content>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        var contentOutputs = Content._makeView(
            view: view[\.content],
            inputs: inputs
        )
        let graph = inputs.owner.graph
        let childComputer = contentOutputs[LayoutOutputKey.self]
        let childEngine = childComputer.map { graph.value(of: $0).engine } ?? LayoutEngineBox { _ in LayoutSize(width: 0, height: 0) }
        let spacing = graph.value(of: view[\.spacing].value) ?? 8.0
        let engine = StackLayout.vertical(children: [childEngine], spacing: spacing)
        let computer = graph.makeInput(LayoutComputer(engine: engine, generation: 1))
        contentOutputs[LayoutOutputKey.self] = computer
        return contentOutputs
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<VStack<Content>>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        Content._makeViewList(
            view: view[\.content],
            inputs: inputs
        )
    }
}
