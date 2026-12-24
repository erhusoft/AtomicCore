import AtomicGraph

/// A view that wraps a modifier's content (`SwiftUI._ViewModifier_Content` in Apple's SwiftUICore).
@frozen public struct _ViewModifier_Content<Modifier: ViewModifier>: _RemoveGlobalActorIsolation, View {
    public typealias Body = Never

    @usableFromInline
    internal init() {}

    public var body: Never {
        fatalError("_ViewModifier_Content.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<_ViewModifier_Content<Modifier>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        inputs.modifierContent[ObjectIdentifier(Modifier.self)]?(inputs) ?? _ViewOutputs()
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<_ViewModifier_Content<Modifier>>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}
