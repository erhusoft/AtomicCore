import SwiftAttributeGraph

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
        var contentOutputs = Content._makeView(
            view: view[\.content],
            inputs: inputs
        )
        let graph = inputs.owner.graph
        let childComputer = contentOutputs[LayoutOutputKey.self]
        let childEngine = childComputer.map { graph.value(of: $0).engine } ?? LayoutEngineBox { _ in LayoutSize(width: 0, height: 0) }
        let engine = LayoutEngineBox { proposal in
            childEngine.size(proposal)
        }
        let computer = graph.makeInput(LayoutComputer(engine: engine, generation: 1))
        contentOutputs[LayoutOutputKey.self] = computer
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
