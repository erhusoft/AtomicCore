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
        _ViewOutputs()
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<_ConditionalContent<TrueContent, FalseContent>>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}
