import AtomicGraph

/// A view that arranges its subviews in a horizontal line (`SwiftUI.HStack` [O, DISENO-FRONTERA §1.4, FASE7 §1]).
public struct HStack<Content: View>: View {
    public typealias Body = Never

    public var alignment: VerticalAlignment
    public var spacing: Double?
    public var content: Content

    public init(
        alignment: VerticalAlignment = .center,
        spacing: Double? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.alignment = alignment
        self.spacing = spacing
        self.content = content()
    }

    public var body: Never {
        fatalError("HStack.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<HStack<Content>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        // If content is a tuple of views, lay them out horizontally
        let content = view[\.content].value
        if let tuple = content.value as? _TupleViewElementProtocol, tuple._elementCount > 1 {
            let spacing = view[\.spacing].value
            return tuple._makeElementViewOutputs(
                source: { content.value },
                horizontalSpacing: { spacing.value ?? 8.0 },
                inputs: inputs)
        }

        if let rows = content.value as? any RowProducingView {
            let spacing = view[\.spacing].value
            return rows.makeRows(
                reading: { content.value },
                arrangement: .row(spacing: { spacing.value ?? 8.0 }),
                inputs: inputs)
        }

        return Content._makeView(
            view: view[\.content],
            inputs: inputs
        )
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<HStack<Content>>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        Content._makeViewList(
            view: view[\.content],
            inputs: inputs
        )
    }
}
