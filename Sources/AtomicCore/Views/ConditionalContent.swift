import AtomicGraph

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
        let source = view.value
        let inputs = inputs.listed()
        inputs.noteVarying()
        return makeBranchOutputs(
            inputs: inputs,
            selection: {
                if case .trueContent = source.value.storage { return 0 }
                return 1
            },
            make: { key, childInputs in
                if key == AnyHashable(0) {
                    let content = childInputs.owner.apply {
                        Attribute(BranchContentRule(source: source) { conditional in
                            if case .trueContent(let content) = conditional.storage { return content }
                            return nil
                        })
                    }
                    if !_viewVaries(TrueContent.self) { childInputs.noteElement() }
                    return TrueContent._makeView(view: _GraphValue(value: content), inputs: childInputs)
                }
                let content = childInputs.owner.apply {
                    Attribute(BranchContentRule(source: source) { conditional in
                        if case .falseContent(let content) = conditional.storage { return content }
                        return nil
                    })
                }
                if !_viewVaries(FalseContent.self) { childInputs.noteElement() }
                return FalseContent._makeView(view: _GraphValue(value: content), inputs: childInputs)
            }
        )
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<_ConditionalContent<TrueContent, FalseContent>>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}
