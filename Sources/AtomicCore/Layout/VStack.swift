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
        var contentOutputs = Content._makeView(
            view: view[\.content],
            inputs: inputs
        )
        let childComputer = contentOutputs[LayoutOutputKey.self]
        let spacing = view[\.spacing].value
        contentOutputs[LayoutOutputKey.self] = makeLayoutOutput(in: inputs.owner) {
            StackLayout.vertical(children: [childEngine(childComputer)], spacing: spacing.value ?? 8.0)
        }

        // Layout items vertically along y-axis
        if let dlAttr = contentOutputs[DisplayListOutputKey.self] {
            contentOutputs[DisplayListOutputKey.self] = makeDisplayListOutput(in: inputs.owner) {
                let gap = spacing.value ?? 8.0
                var currentY: Double = 0
                return dlAttr.value.items.map { item in
                    var item = item
                    item.frame.y += currentY
                    currentY += (item.size.height > 0 ? item.size.height : 22.0) + gap
                    return item
                }
            }
        }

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
