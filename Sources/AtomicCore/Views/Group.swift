import AtomicGraph

/// A container that groups views without introducing a new layout element (`SwiftUI.Group`).
public struct Group<Content> {
    public var content: Content

    /// Makes the content with a builder that is not the one of the views.
    @_spi(Host) public init(_content content: Content) { self.content = content }
}

extension Group: View where Content: View {
    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        content
    }

    public static func _makeView(
        view: _GraphValue<Group<Content>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        Content._makeView(view: view[\.content], inputs: inputs)
    }
}

extension Group: Equatable where Content: Equatable {}
extension Group: Sendable where Content: Sendable {}
