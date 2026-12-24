import AtomicGraph

/// Base class for type-erased view storage (`SwiftUI.AnyViewStorageBase` in Apple's SwiftUICore).
@usableFromInline
internal class AnyViewStorageBase: ComparedByContent {
    @usableFromInline
    var comparedContent: Any? { content }

    @usableFromInline
    var childType: ObjectIdentifier {
        fatalError("AnyViewStorageBase.childType must be overridden")
    }

    @usableFromInline
    var content: Any {
        fatalError("AnyViewStorageBase.content must be overridden")
    }

    @usableFromInline
    func makeView(source: Attribute<AnyView>, inputs: _ViewInputs) -> _ViewOutputs {
        fatalError("AnyViewStorageBase.makeView must be overridden")
    }

    @usableFromInline
    init() {}
}

internal final class AnyViewStorage<V: View>: AnyViewStorageBase {
    let view: V

    init(view: V) {
        self.view = view
        super.init()
    }

    override var childType: ObjectIdentifier {
        ObjectIdentifier(V.self)
    }

    override var content: Any {
        view
    }

    override func makeView(source: Attribute<AnyView>, inputs: _ViewInputs) -> _ViewOutputs {
        let input = inputs.owner.apply {
            Attribute(BranchContentRule(source: source) { ($0.storage as? AnyViewStorage<V>)?.view })
        }
        return V._makeView(view: _GraphValue(value: input), inputs: inputs)
    }
}

/// A type-erased view (`SwiftUI.AnyView` in Apple's SwiftUICore).
@frozen public struct AnyView: _RemoveGlobalActorIsolation, View {
    @usableFromInline
    internal var storage: AnyViewStorageBase

    public init<V: View>(_ view: V) {
        self.storage = AnyViewStorage(view: view)
    }

    @_alwaysEmitIntoClient public init<V: View>(erasing view: V) {
        self.init(view)
    }

    /// The view that `value` is, or `nil` when it is not one.
    public init?(_fromValue value: Any) {
        guard let view = value as? any View else { return nil }
        func erased<V: View>(_ view: V) -> AnyView { AnyView(view) }
        self = erased(view)
    }

    /// The view it stands for.
    @_spi(Host) public var _content: Any { storage.content }

    public typealias Body = Never

    public var body: Never {
        fatalError("AnyView.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<AnyView>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let source = view.value
        inputs.noteVarying()
        return makeBranchOutputs(
            inputs: inputs,
            selection: { source.value.storage.childType },
            goesFirst: true,
            make: { _, childInputs in
                let storage = source.value.storage
                if !((storage.content as? any View).map { _viewVaries(type(of: $0)) } ?? false) { childInputs.noteElement() }
                return storage.makeView(source: source, inputs: childInputs)
            }
        )
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<AnyView>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}
