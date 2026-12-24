import AtomicGraph

/// A piece of user interface (`SwiftUI.View` protocol in Apple's SwiftUICore [O, DISENO-FRONTERA §1.4, §3]).
@MainActor @preconcurrency public protocol View {
    /// The type of view representing the body of this view.
    associatedtype Body: View

    /// The content and behavior of the view.
    @ViewBuilder @MainActor @preconcurrency var body: Self.Body { get }

    /// Creates the graph outputs for this view.
    nonisolated static func _makeView(
        view: _GraphValue<Self>,
        inputs: _ViewInputs
    ) -> _ViewOutputs

    /// Creates the graph list outputs for this view.
    nonisolated static func _makeViewList(
        view: _GraphValue<Self>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs
}

nonisolated extension View {
    /// Default implementation for `_makeView` that evaluates `body` inside the graph and delegates to `Body._makeView`.
    nonisolated public static func _makeView(
        view: _GraphValue<Self>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        _makeBody(view: view, inputs: inputs)
    }

    /// The outputs of `body`, for a view that has them made with other inputs.
    @_spi(Host) nonisolated public static func _makeBody(
        view: _GraphValue<Self>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        var inputs = inputs
        if isWhole(Self.self) { (inputs.container, inputs.branch) = (nil, nil) }
        let observation = BodyObservation(host: inputs.base.host)
        let view = animated(view.value, inputs: inputs)
        let bodyAttribute = inputs.owner.apply {
            Attribute(
                ViewBodyRule(
                    view: view,
                    host: inputs.base.host,
                    subgraph: inputs.owner,
                    environment: inputs.base.environment,
                    observation: observation,
                    place: inputs.rowScope?.next()
                )
            )
        }
        observation.attach(bodyAttribute)
        return Self.Body._makeView(view: _GraphValue(value: bodyAttribute), inputs: inputs)
    }

    /// Default implementation for `_makeViewList` that delegates to `Body._makeViewList`.
    nonisolated public static func _makeViewList(
        view: _GraphValue<Self>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }

    /// Applies a modifier to a view and returns a new view (`SwiftUI.View.modifier`).
    @inlinable nonisolated public func modifier<T: ViewModifier>(_ modifier: T) -> ModifiedContent<Self, T> {
        ModifiedContent(content: self, modifier: modifier)
    }
}

/// A rule that evaluates `view.body` in the attribute graph, equivalent to Apple's `ViewBodyAccessor`.
internal struct ViewBodyRule<V: View>: StatefulRule {
    typealias Value = V.Body

    let view: Attribute<V>
    weak var host: GraphHost?
    let subgraph: Subgraph?
    let environment: Attribute<EnvironmentValues>?
    let observation: BodyObservation?
    /// Where the view is in a row of a lazy stack.
    private var place: RowPlace?
    private var propertyCache: DynamicPropertyCache.Instance?
    private var opener: BodyOpener?

    init(
        view: Attribute<V>,
        host: GraphHost? = nil,
        subgraph: Subgraph? = nil,
        environment: Attribute<EnvironmentValues>? = nil,
        observation: BodyObservation? = nil,
        place: RowPlace? = nil
    ) {
        self.observation = observation
        self.place = place
        self.view = view
        self.host = host
        self.subgraph = subgraph
        self.environment = environment
    }

    mutating func updateValue() {
        var v = view.value
        if propertyCache == nil, let host, let subgraph {
            propertyCache = DynamicPropertyCache.make(
                for: v,
                subgraph: subgraph,
                host: host,
                environment: environment,
                place: place,
                memory: place?.memory
            )
            place?.forget()
        }
        propertyCache?.update(&v)
        nonisolated(unsafe) let viewCopy = v
        nonisolated(unsafe) var evaluated: V.Body!
        let obs = observation
        if opener == nil, let host, let subgraph {
            opener = BodyOpener(host: host, owner: subgraph, environment: environment, memory: place?.memory)
        }
        let outer = opener?.begin()
        nonisolated(unsafe) let (source, properties) = (view, propertyCache)
        MainActor.assumeIsolated {
            evaluated = obs.map { $0.track(source, properties) { viewCopy.body } } ?? viewCopy.body
        }
        opener?.end(outer: outer ?? nil)
        value = evaluated
    }
}

extension Never: View {
    public typealias Body = Never

    nonisolated public var body: Never {
        fatalError("Never.body cannot be evaluated")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<Never>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        _ViewOutputs()
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<Never>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}

/// A view that displays nothing (`SwiftUI.EmptyView` [O, DISENO-FRONTERA §1.4, FASE2 §1.2, FASE3 §1.1]).
public struct EmptyView: _RemoveGlobalActorIsolation, View, Equatable, Sendable {
    public typealias Body = Never

    /// Creates an empty view.
    public init() {}

    public var body: Never {
        fatalError("EmptyView.body cannot be evaluated")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<EmptyView>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        inputs.noteVarying()
        return _ViewOutputs()
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<EmptyView>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}

extension Optional: View where Wrapped: View {
    public typealias Body = Never

    public var body: Never {
        fatalError("Optional.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<Optional<Wrapped>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let source = view.value
        let inputs = inputs.listed()
        inputs.noteVarying()
        return makeBranchOutputs(
            inputs: inputs,
            selection: { source.value == nil ? 0 : 1 },
            make: { key, childInputs in
                guard key == AnyHashable(1) else { return _ViewOutputs() }
                let content = childInputs.owner.apply {
                    Attribute(BranchContentRule(source: source) { $0 })
                }
                if !_viewVaries(Wrapped.self) { childInputs.noteElement() }
                return Wrapped._makeView(view: _GraphValue(value: content), inputs: childInputs)
            }
        )
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<Optional<Wrapped>>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}

