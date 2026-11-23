import SwiftAttributeGraph

/// A container that groups views without introducing a new layout element (`SwiftUI.Group`).
public struct Group<Content: View>: View {
    public var content: Content

    @inlinable public init(@ViewBuilder content: () -> Content) {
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
