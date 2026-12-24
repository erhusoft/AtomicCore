import AtomicGraph

/// A modifier that you apply to a view or another view modifier, producing a different version of the original value
/// (`SwiftUI.ViewModifier` in Apple's SwiftUICore).
@MainActor @preconcurrency public protocol ViewModifier {
    /// The type of view representing the body of this view modifier.
    associatedtype Body: View

    /// The type of content view passed to this modifier.
    typealias Content = _ViewModifier_Content<Self>

    /// Gets the current body of the caller.
    @ViewBuilder func body(content: Self.Content) -> Self.Body

    /// Creates the graph outputs for this modifier.
    nonisolated static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs

    /// Creates the graph list outputs for this modifier.
    nonisolated static func _makeViewList(
        modifier: _GraphValue<Self>,
        inputs: _ViewListInputs,
        body: @escaping (_Graph, _ViewListInputs) -> _ViewListOutputs
    ) -> _ViewListOutputs
}

nonisolated extension ViewModifier {
    /// Default implementation for `_makeView` that evaluates `body(content:)` inside the graph. The modified content
    /// is built wherever the body places its `content`.
    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        let key = ObjectIdentifier(Self.self)
        // Content of an enclosing modifier of the same type, visible again inside this modifier's own content.
        let enclosing = inputs.modifierContent[key]
        var bodyInputs = inputs
        bodyInputs.modifierContent[key] = { contentInputs in
            var contentInputs = contentInputs
            contentInputs.modifierContent[key] = enclosing
            return body(_Graph(), contentInputs)
        }
        let observation = BodyObservation(host: inputs.base.host)
        let modifier = animated(modifier.value, inputs: inputs)
        let view = inputs.owner.apply {
            Attribute(
                ModifierBodyRule(
                    modifier: modifier,
                    host: inputs.base.host,
                    subgraph: inputs.owner,
                    environment: inputs.base.environment,
                    observation: observation,
                    place: inputs.rowScope?.next()
                )
            )
        }
        observation.attach(view)
        return Body._makeView(view: _GraphValue(value: view), inputs: bodyInputs)
    }

    /// Default implementation for `_makeViewList`.
    nonisolated public static func _makeViewList(
        modifier: _GraphValue<Self>,
        inputs: _ViewListInputs,
        body: @escaping (_Graph, _ViewListInputs) -> _ViewListOutputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}

/// Evaluates `modifier.body(content:)`, connecting the modifier's dynamic properties.
private struct ModifierBodyRule<Modifier: ViewModifier>: StatefulRule {
    typealias Value = Modifier.Body

    let modifier: Attribute<Modifier>
    weak var host: GraphHost?
    let subgraph: Subgraph
    let environment: Attribute<EnvironmentValues>
    let observation: BodyObservation
    /// Where the view is in a row of a lazy stack.
    private var place: RowPlace?
    private var propertyCache: DynamicPropertyCache.Instance?

    init(modifier: Attribute<Modifier>, host: GraphHost?, subgraph: Subgraph, environment: Attribute<EnvironmentValues>,
         observation: BodyObservation, place: RowPlace?) {
        self.place = place
        self.observation = observation
        self.modifier = modifier
        self.host = host
        self.subgraph = subgraph
        self.environment = environment
    }

    mutating func updateValue() {
        var current = modifier.value
        if propertyCache == nil, let host {
            propertyCache = DynamicPropertyCache.make(
                for: current,
                subgraph: subgraph,
                host: host,
                environment: environment,
                place: place,
                memory: place?.memory
            )
            place?.forget()
        }
        propertyCache?.update(&current)
        value = observation.track(modifier, propertyCache) {
            onMain({ $0.body(content: _ViewModifier_Content<Modifier>()) }, current)
        }
    }
}

nonisolated extension ViewModifier where Self.Body == Never {
    /// A primitive modifier without graph code of its own leaves its content as it is.
    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        body(_Graph(), inputs)
    }

    /// Default body for primitive modifiers that produce `Never`.
    public func body(content: Self.Content) -> Self.Body {
        fatalError("\(Self.self) is a primitive ViewModifier and has no body")
    }
}

/// An empty modifier that returns content unaltered (`SwiftUI.EmptyModifier` in Apple's SwiftUICore).
@frozen public struct EmptyModifier: _RemoveGlobalActorIsolation, ViewModifier {
    public static let identity = EmptyModifier()

    public typealias Body = Never

    @inlinable public init() {}

    nonisolated public static func _makeView(
        modifier: _GraphValue<EmptyModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        body(_Graph(), inputs)
    }

    nonisolated public static func _makeViewList(
        modifier: _GraphValue<EmptyModifier>,
        inputs: _ViewListInputs,
        body: @escaping (_Graph, _ViewListInputs) -> _ViewListOutputs
    ) -> _ViewListOutputs {
        body(_Graph(), inputs)
    }
}

/// A modifier whose changes, but not those of the view it is on, happen in a transaction of their own.
struct _ModifierInTransaction<Base: ViewModifier>: _RemoveGlobalActorIsolation, ViewModifier {
    let base: Base
    let transform: (inout Transaction) -> Void

    func body(content: Content) -> some View {
        content.transaction(transform) { $0.modifier(base) }
    }
}

nonisolated extension ViewModifier {
    /// This modifier and then `modifier` (`SwiftUI.ViewModifier.concat(_:)`).
    @inlinable nonisolated public func concat<T>(_ modifier: T) -> ModifiedContent<Self, T> {
        ModifiedContent(content: self, modifier: modifier)
    }

    /// Changes the transaction of what this modifier does (`SwiftUI.ViewModifier.transaction(_:)`).
    nonisolated public func transaction(_ transform: @escaping (inout Transaction) -> Void) -> some ViewModifier {
        _ModifierInTransaction(base: self, transform: transform)
    }

    /// Animates what this modifier does (`SwiftUI.ViewModifier.animation(_:)`).
    nonisolated public func animation(_ animation: Animation?) -> some ViewModifier {
        _ModifierInTransaction(base: self) { if !$0.disablesAnimations { $0.animation = animation } }
    }
}
