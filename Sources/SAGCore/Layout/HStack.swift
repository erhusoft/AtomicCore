import SwiftAttributeGraph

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
        let graph = inputs.owner.graph
        let spacing = view[\.spacing].value.value ?? 8.0

        // If content has child views, unpack and lay them out horizontally
        let contentVal = view[\.content].value.value
        let mirror = Mirror(reflecting: contentVal)
        let tupleChildren = mirror.children.compactMap { $0.value }

        let innerTuple = tupleChildren.first ?? contentVal
        let innerMirror = Mirror(reflecting: innerTuple)
        let subviews = innerMirror.children.compactMap { $0.value as? any View }

        if subviews.count > 1 {
            var combined: _ViewOutputs?
            for v in subviews {
                let out = _makeDynamicHStackChild(v, inputs: inputs)
                if let prev = combined {
                    combined = inputs.owner.apply { _combineHorizontalViewOutputs(prev, out, spacing: spacing, graph: graph) }
                } else {
                    combined = out
                }
            }
            if let result = combined {
                return result
            }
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

private func _makeDynamicHStackChild<V: View>(_ view: V, inputs: _ViewInputs) -> _ViewOutputs {
    let input = inputs.owner.apply { Attribute(value: view) }
    return V._makeView(view: _GraphValue(value: input), inputs: inputs)
}
