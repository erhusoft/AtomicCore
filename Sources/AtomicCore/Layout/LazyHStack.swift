import Foundation
import AtomicGraph

/// A view that arranges its children in a line that grows horizontally, creating items only as needed (`SwiftUI.LazyHStack`).
public struct LazyHStack<Content: View>: _RemoveGlobalActorIsolation, View {
    public typealias Body = Never

    public let alignment: VerticalAlignment
    public let spacing: CGFloat?
    public let pinnedViews: PinnedScrollableViews
    public let content: Content

    public init(
        alignment: VerticalAlignment = .center,
        spacing: CGFloat? = nil,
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
        let window = LazyViewportWindow(in: inputs.owner, host: inputs.base.host)
        var outputs = Content._makeView(
            view: _GraphValue(value: inputs.owner.apply { Attribute(LazyHStackContentRule(stack: view.value)) }),
            inputs: inputs.arrangedLazily(.row(spacing: { view.value.value.spacing }, alignment: { view.value.value.alignment }), window: window)
        )
        let stack = view.value
        wrapNode(&outputs, owner: inputs.owner, isContainer: true) {
            window.readRevision()
            return $0.fillingAcross(
                vertical: false, factor: stack.value.alignment.factor, pinned: stack.value.pinnedViews,
                spacing: stack.value.spacing, window: window)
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
