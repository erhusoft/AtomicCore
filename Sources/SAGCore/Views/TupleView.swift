/// A view created from a tuple of view values (`SwiftUI.TupleView` in Apple's SwiftUICore).
@frozen public struct TupleView<T>: View {
    public var value: T

    @inlinable public init(_ value: T) {
        self.value = value
    }

    public typealias Body = Never

    public var body: Never {
        fatalError("TupleView.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<TupleView<T>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        _ViewOutputs()
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<TupleView<T>>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}
