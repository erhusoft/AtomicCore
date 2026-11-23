/// An internal view that represents either of two views in a conditional branch (`SwiftUI._ConditionalContent`).
@frozen public struct _ConditionalContent<TrueContent, FalseContent> {
    @frozen public enum Storage {
        case trueContent(TrueContent)
        case falseContent(FalseContent)
    }

    public let storage: Storage

    public init(storage: Storage) {
        self.storage = storage
    }
}

extension _ConditionalContent: View where TrueContent: View, FalseContent: View {
    public typealias Body = Never

    public var body: Never {
        fatalError("_ConditionalContent.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<_ConditionalContent<TrueContent, FalseContent>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let graph = inputs.owner.graph
        let conditional = graph.value(of: view.value)
        switch conditional.storage {
        case .trueContent(let trueView):
            return TrueContent._makeView(
                view: _GraphValue(value: graph.makeInput(trueView)),
                inputs: inputs
            )
        case .falseContent(let falseView):
            return FalseContent._makeView(
                view: _GraphValue(value: graph.makeInput(falseView)),
                inputs: inputs
            )
        }
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<_ConditionalContent<TrueContent, FalseContent>>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}
