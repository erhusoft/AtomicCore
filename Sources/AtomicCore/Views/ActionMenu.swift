import AtomicGraph

/// Where a menu finds its items: the buttons of its content, as they are when it is opened.
public final class _MenuSource {
    public var items: () -> [(title: String, action: () -> Void)] = { [] }

    public init() {}
}

/// Keeps the content of a menu in the hierarchy without drawing it, and tells `source` how to list its buttons.
public struct _MenuSourceModifier: ViewModifier {
    public var source: _MenuSource

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_MenuSourceModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, owner: inputs.owner) { child in
            value.value.source.items = {
                let drawn = child.items(in: LayoutRect(size: child.size(ProposedLayoutSize.unspecified)))
                // A button is its press region and the texts inside it. Disabled ones have no region.
                return drawn.compactMap { item in
                    guard case let .hitRegion(region)? = item.content, region.kind == .press else { return nil }
                    let title = drawn.compactMap { other -> String? in
                        guard case let .text(string, _, _, _, _, _, _, _, _)? = other.content,
                              other.frame.x >= item.frame.x, other.frame.x < item.frame.x + item.size.width,
                              other.frame.y >= item.frame.y, other.frame.y < item.frame.y + item.size.height
                        else { return nil }
                        return string
                    }.joined(separator: " ")
                    return (title, region.action)
                }
            }
            return LayoutEngineBox(priority: child.priority, measure: { _ in .zero }, draw: { _ in [] })
        }
        return outputs
    }
}

extension View {
    nonisolated public func _menuSource(_ source: _MenuSource) -> ModifiedContent<Self, _MenuSourceModifier> {
        modifier(_MenuSourceModifier(source: source))
    }
}
