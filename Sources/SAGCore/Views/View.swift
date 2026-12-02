import SwiftAttributeGraph

/// A piece of user interface (`SwiftUI.View` protocol in Apple's SwiftUICore [O, DISENO-FRONTERA §1.4, §3]).
public protocol View {
    /// The type of view representing the body of this view.
    associatedtype Body: View

    /// The content and behavior of the view.
    @ViewBuilder var body: Self.Body { get }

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

extension View {
    /// Default implementation for `_makeView` that evaluates `body` inside the graph and delegates to `Body._makeView`.
    nonisolated public static func _makeView(
        view: _GraphValue<Self>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let bodyAttribute = inputs.owner.graph.makeStatefulRule(
            ViewBodyRule(
                view: view.value,
                host: inputs.base.host,
                subgraph: inputs.owner,
                environment: inputs.base.environment
            ),
            comparison: .comparison(.equatableUnlessPOD)
        )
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
    private var propertyCache: DynamicPropertyCache.Instance?

    init(
        view: Attribute<V>,
        host: GraphHost? = nil,
        subgraph: Subgraph? = nil,
        environment: Attribute<EnvironmentValues>? = nil
    ) {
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
                environment: environment
            )
        }
        propertyCache?.update(&v)
        value = v.body
    }
}

extension Never: View {
    public typealias Body = Never

    public var body: Never {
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
public struct EmptyView: View, Equatable, Sendable {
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
        _ViewOutputs()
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
        if let _ = inputs.owner.graph.value(of: view.value) {
            let wrappedAttr = inputs.owner.graph.makeRule(
                OptionalUnwrapRule(view: view.value),
                comparison: .comparison(.equatableUnlessPOD)
            )
            return Wrapped._makeView(view: _GraphValue(value: wrappedAttr), inputs: inputs)
        }
        return _ViewOutputs()
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<Optional<Wrapped>>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}

internal struct OptionalUnwrapRule<V: View>: Rule {
    let view: Attribute<V?>

    init(view: Attribute<V?>) {
        self.view = view
    }

    var value: V {
        guard let unwrapped = view.value else {
            fatalError("OptionalUnwrapRule evaluated with nil value")
        }
        return unwrapped
    }
}
