import AtomicGraph

/// A view that adapts to the space there is by showing the first of its views that fits (`SwiftUI.ViewThatFits`).
///
/// A view fits when its ideal size is not larger than the size proposed, along the axes asked for. When none does, the
/// last one is shown.
public struct ViewThatFits<Content: View>: _RemoveGlobalActorIsolation, View {
    public typealias Body = Never

    var axes: Axis.Set
    public var content: Content

    public init(in axes: Axis.Set = [.horizontal, .vertical], @ViewBuilder content: () -> Content) {
        self.axes = axes
        self.content = content()
    }

    public var body: Never {
        fatalError("ViewThatFits.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs {
        let container = view.value
        var outputs = Content._makeView(
            view: view[\.content],
            inputs: inputs.arranged(.fitting(axes: { container.value.axes }, around: inputs.arrangement))
        )
        wrapNode(&outputs, owner: inputs.owner, isContainer: true) { child in
            LayoutEngineBox(measure: { child.size($0) }, draw: { child.items(in: $0) })
        }
        return outputs
    }
}
