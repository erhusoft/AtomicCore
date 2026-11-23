import SwiftAttributeGraph

/// A modifier that you apply to a view or another view modifier, producing a different version of the original value
/// (`SwiftUI.ViewModifier` in Apple's SwiftUICore).
public protocol ViewModifier {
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

extension ViewModifier {
    /// Default implementation for `_makeView` that evaluates `body(content:)` inside the graph.
    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        _ViewOutputs()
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

extension ViewModifier where Self.Body == Never {
    /// Default body for primitive modifiers that produce `Never`.
    public func body(content: Self.Content) -> Self.Body {
        fatalError("\(Self.self) is a primitive ViewModifier and has no body")
    }
}

/// An empty modifier that returns content unaltered (`SwiftUI.EmptyModifier` in Apple's SwiftUICore).
@frozen public struct EmptyModifier: ViewModifier {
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
