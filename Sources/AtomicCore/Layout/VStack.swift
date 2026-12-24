import Foundation
import AtomicGraph

/// A view that arranges its subviews in a vertical line (`SwiftUI.VStack` [O, DISENO-FRONTERA §1.4, FASE7 §1]).
public struct VStack<Content: View>: _RemoveGlobalActorIsolation, View {
    public typealias Body = Never

    public var alignment: HorizontalAlignment
    public var spacing: CGFloat?
    public var content: Content

    public init(
        alignment: HorizontalAlignment = .center,
        spacing: CGFloat? = nil,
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
        return inputs.asOneRow(inputs.arranging(
            Content.self, as: .column(spacing: { spacing.value }, alignment: { alignment.value })
        ) { Content._makeView(view: view[\.content], inputs: $0) })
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
