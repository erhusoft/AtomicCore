import SwiftAttributeGraph

/// A value with an applied modifier (`SwiftUI.ModifiedContent` in Apple's SwiftUICore).
@frozen public struct ModifiedContent<Content, Modifier> {
    public typealias Body = Never

    /// The content view or modifier being modified.
    public var content: Content

    /// The modifier applied to the content.
    public var modifier: Modifier

    /// Creates an instance with the given content and modifier.
    @inlinable nonisolated public init(content: Content, modifier: Modifier) {
        self.content = content
        self.modifier = modifier
    }
}

extension ModifiedContent: Equatable where Content: Equatable, Modifier: Equatable {
    public static func == (a: ModifiedContent<Content, Modifier>, b: ModifiedContent<Content, Modifier>) -> Bool {
        a.content == b.content && a.modifier == b.modifier
    }
}

extension ModifiedContent: Sendable where Content: Sendable, Modifier: Sendable {}

extension ModifiedContent: View where Content: View, Modifier: ViewModifier {
    public var body: Never {
        fatalError("ModifiedContent.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<ModifiedContent<Content, Modifier>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        Modifier._makeView(
            modifier: view[\.modifier],
            inputs: inputs
        ) { graph, bodyInputs in
            Content._makeView(
                view: view[\.content],
                inputs: bodyInputs
            )
        }
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<ModifiedContent<Content, Modifier>>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        Modifier._makeViewList(
            modifier: view[\.modifier],
            inputs: inputs
        ) { graph, bodyInputs in
            Content._makeViewList(
                view: view[\.content],
                inputs: bodyInputs
            )
        }
    }
}

extension ModifiedContent: ViewModifier where Content: ViewModifier, Modifier: ViewModifier {
    nonisolated public static func _makeView(
        modifier: _GraphValue<ModifiedContent<Content, Modifier>>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        Modifier._makeView(
            modifier: modifier[\.modifier],
            inputs: inputs
        ) { graph, innerInputs in
            Content._makeView(
                modifier: modifier[\.content],
                inputs: innerInputs,
                body: body
            )
        }
    }

    nonisolated public static func _makeViewList(
        modifier: _GraphValue<ModifiedContent<Content, Modifier>>,
        inputs: _ViewListInputs,
        body: @escaping (_Graph, _ViewListInputs) -> _ViewListOutputs
    ) -> _ViewListOutputs {
        Modifier._makeViewList(
            modifier: modifier[\.modifier],
            inputs: inputs
        ) { graph, innerInputs in
            Content._makeViewList(
                modifier: modifier[\.content],
                inputs: innerInputs,
                body: body
            )
        }
    }
}
