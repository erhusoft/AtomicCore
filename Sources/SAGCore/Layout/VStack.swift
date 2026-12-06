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
        let childComputer = contentOutputs[LayoutOutputKey.self]
        let childEngine = childComputer.map { $0.value.engine } ?? LayoutEngineBox { _ in LayoutSize(width: 0, height: 0) }
        let spacing = view[\.spacing].value.value ?? 8.0
        let engine = StackLayout.vertical(children: [childEngine], spacing: spacing)
        let computer = inputs.owner.apply { Attribute(value: LayoutComputer(engine: engine, generation: 1)) }
        contentOutputs[LayoutOutputKey.self] = computer

        // Layout items vertically along y-axis
        if let dlAttr = contentOutputs[DisplayListOutputKey.self] {
            let dl: DisplayList = dlAttr.value
            var currentY: Double = 0
            var positionedItems: [DisplayListItem] = []
            for var item in dl.items {
                item.frame.y += currentY
                let itemHeight = item.size.height > 0 ? item.size.height : 22.0
                currentY += itemHeight + spacing
                positionedItems.append(item)
            }
            contentOutputs[DisplayListOutputKey.self] = inputs.owner.apply { Attribute(value: DisplayList(items: positionedItems)) }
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
