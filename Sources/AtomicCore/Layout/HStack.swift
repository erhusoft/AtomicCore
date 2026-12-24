import Foundation
import AtomicGraph

/// A view that arranges its subviews in a horizontal line (`SwiftUI.HStack` [O, DISENO-FRONTERA §1.4, FASE7 §1]).
public struct HStack<Content: View>: _RemoveGlobalActorIsolation, View {
    public typealias Body = Never

    public var alignment: VerticalAlignment
    public var spacing: CGFloat?
    public var content: Content

    public init(
        alignment: VerticalAlignment = .center,
        spacing: CGFloat? = nil,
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
        let spacing = view[\.spacing].value
        let alignment = view[\.alignment].value
        let environment = inputs.base.environment
        return inputs.asOneRow(inputs.arranging(
            Content.self, as: .row(spacing: { spacing.value }, alignment: { alignment.value },
                                   mirrored: { environment.value.layoutDirection == .rightToLeft })
        ) { Content._makeView(view: view[\.content], inputs: $0) })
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
