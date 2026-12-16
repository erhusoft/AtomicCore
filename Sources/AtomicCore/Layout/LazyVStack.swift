import AtomicGraph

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
            view: _GraphValue(value: inputs.owner.apply { Attribute(LazyVStackContentRule(stack: view.value)) }),
            inputs: inputs.arranged(.column(spacing: { view.value.value.spacing ?? 8 }, alignment: { view.value.value.alignment }))
        )

        var outputs = contentOutputs

        let childComputer = contentOutputs[LayoutOutputKey.self]
        let container = view.value
        outputs[LayoutOutputKey.self] = makeLayoutOutput(in: inputs.owner) {
            StackLayout.vertical(children: [childEngine(childComputer)], spacing: container.value.spacing ?? 8)
        }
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
