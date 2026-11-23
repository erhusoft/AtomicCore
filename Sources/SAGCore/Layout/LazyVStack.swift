import SwiftAttributeGraph

/// A view that arranges its children in a line that grows vertically, creating items only as needed (`SwiftUI.LazyVStack`).
public struct LazyVStack<Content: View>: View {
    public typealias Body = Never

    public let alignment: HorizontalAlignment
    public let spacing: Double?
    public let pinnedViews: PinnedScrollableViews
    public let content: Content

    public init(
        alignment: HorizontalAlignment = .center,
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
        fatalError("LazyVStack.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<LazyVStack<Content>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let contentOutputs = Content._makeView(
            view: _GraphValue(value: inputs.owner.graph.makeRule(LazyVStackContentRule(stack: view.value))),
            inputs: inputs
        )

        var outputs = contentOutputs
        let graph = inputs.owner.graph

        let childComputer = contentOutputs[LayoutOutputKey.self]
        let childEngine = childComputer.map { graph.value(of: $0).engine } ?? LayoutEngineBox { _ in LayoutSize(width: 0, height: 0) }

        let s = graph.value(of: view.value).spacing ?? 8
        let engine = StackLayout.vertical(children: [childEngine], spacing: s)
        let computer = graph.makeInput(LayoutComputer(engine: engine, generation: 1))
        outputs[LayoutOutputKey.self] = computer
        return outputs
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<LazyVStack<Content>>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}

private struct LazyVStackContentRule<Content: View>: Rule {
    let stack: Attribute<LazyVStack<Content>>

    var value: Content {
        stack.value.content
    }
}

/// A set of views that are pinned to the bounds of a scrollable view (`SwiftUI.PinnedScrollableViews`).
public struct PinnedScrollableViews: OptionSet, Sendable {
    public let rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    public static let sectionHeaders = PinnedScrollableViews(rawValue: 1 << 0)
    public static let sectionFooters = PinnedScrollableViews(rawValue: 1 << 1)
}
