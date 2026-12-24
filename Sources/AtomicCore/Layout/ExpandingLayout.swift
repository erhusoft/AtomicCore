import AtomicGraph

/// A view as large as what it is offered, whatever it holds, and with no size of its own when it is offered none.
struct _ExpandingModifier: _RemoveGlobalActorIsolation, ViewModifier {
    /// The sides where it does so. In the others it is as large as what it holds.
    let axes: Axis.Set

    func body(content: Content) -> some View { content }

    nonisolated static func _makeView(
        modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, in: inputs) { child in
            let axes = value.value.axes
            let node = LayoutEngineBox(
                priority: child.priority,
                measure: { proposal in
                    var size = LayoutSize(width: proposal.width ?? 0, height: proposal.height ?? 0)
                    guard axes != [.horizontal, .vertical] else { return size }
                    let own = child.size(proposal)
                    if !axes.contains(.horizontal) { size.width = own.width }
                    if !axes.contains(.vertical) { size.height = own.height }
                    return size
                },
                draw: { child.items(in: $0) })
            node.blocksStandardGuides = true
            node.spacingSource = .standard
            return node
        }
        return outputs
    }
}

nonisolated extension View {
    /// Takes all the room it is offered in `axes`, without measuring what it holds, and none when it is offered none.
    @_spi(Host) public func _expanding(_ axes: Axis.Set = [.horizontal, .vertical]) -> some View {
        modifier(_ExpandingModifier(axes: axes))
    }
}

/// A field: it is never wider than what it is offered, even with less than what its border takes.
struct _FieldWidthModifier: _RemoveGlobalActorIsolation, ViewModifier {
    /// How wide it is when it is offered no width, if not as much as what it holds.
    let idealWidth: CGFloat?

    func body(content: Content) -> some View { content }

    nonisolated static func _makeView(
        modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, in: inputs) { child in
            let idealWidth = value.value.idealWidth
            let node = LayoutEngineBox(
                priority: child.priority,
                measure: { proposal in
                    var size = child.size(proposal)
                    if let width = proposal.width { size.width = min(size.width, max(0, width)) } else if let idealWidth { size.width = idealWidth }
                    return size
                },
                draw: { child.items(in: $0) })
            node.forwardGuides(of: child) { LayoutRect(origin: .zero, size: $0) }
            return node
        }
        return outputs
    }
}

nonisolated extension View {
    /// Lets a field be narrower than its border.
    @_spi(Host) public func _fieldWidth(ideal: CGFloat? = nil) -> some View {
        modifier(_FieldWidthModifier(idealWidth: ideal))
    }
}
