import AtomicGraph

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
        let spacing = view[\.spacing].value
        let alignment = view[\.alignment].value
        return inputs.asOneRow(Content._makeView(
            view: view[\.content],
            inputs: inputs.arranged(.column(spacing: { spacing.value ?? 8.0 }, alignment: { alignment.value }))
        ))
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
