import SwiftAttributeGraph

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
        let conditional = view.value.value
        switch conditional.storage {
        case .trueContent(let trueView):
            let attr = inputs.owner.apply { Attribute(value: trueView) }
            return TrueContent._makeView(
                view: _GraphValue(value: attr),
                inputs: inputs
            )
        case .falseContent(let falseView):
            let attr = inputs.owner.apply { Attribute(value: falseView) }
            return FalseContent._makeView(
                view: _GraphValue(value: attr),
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
