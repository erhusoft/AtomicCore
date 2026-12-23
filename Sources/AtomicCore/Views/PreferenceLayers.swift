import AtomicGraph

/// Reads a preference of the content and puts what it makes of it behind or in front of the content.
struct _PreferenceLayerModifier<Key: PreferenceKey, Layer: View>: ViewModifier {
    let alignment: Alignment
    let isOverlay: Bool
    let layer: (Key.Value) -> Layer

    func body(content: Content) -> some View {
        content
    }

    nonisolated static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs.reading(Key.self))
        let value = modifier.value
        let preferences = outputs[PreferenceOutputKey.self]
        let content = inputs.owner.apply {
            Attribute(PreferenceLayerRule<Key, Layer>(modifier: value, preferences: preferences))
        }
        let layerOutputs = Layer._makeView(view: _GraphValue(value: content), inputs: inputs.arranged(nil))
        let isOverlay = inputs.owner.apply { value.value.isOverlay }
        outputs[PreferenceOutputKey.self] = combinePreferences(
            isOverlay ? [outputs, layerOutputs] : [layerOutputs, outputs], in: inputs.owner)
        let layer = layerOutputs[LayoutOutputKey.self]
        wrapNode(&outputs, owner: inputs.owner) { child in
            let engine = childEngine(layer)
            let alignment = value.value.alignment
            return child.redrawing { frame in
                let size = engine.size(proposing: frame.size)
                let area = LayoutRect(x: frame.origin.x + (frame.width - size.width) * alignment.horizontal.factor,
                                      y: frame.origin.y + (frame.height - size.height) * alignment.vertical.factor,
                                      width: size.width, height: size.height)
                return isOverlay ? child.items(in: frame) + engine.items(in: area)
                    : engine.items(in: area) + child.items(in: frame)
            }
        }
        return outputs
    }
}

private struct PreferenceLayerRule<Key: PreferenceKey, Layer: View>: Rule {
    let modifier: Attribute<_PreferenceLayerModifier<Key, Layer>>
    let preferences: Attribute<PreferenceValues>?

    var value: Layer {
        modifier.value.layer(preferences?.value[Key.self] ?? Key.defaultValue)
    }
}

extension View {
    /// Puts what `transform` makes of the value of `key` in this view over it
    /// (`SwiftUI.View.overlayPreferenceValue(_:alignment:_:)`).
    nonisolated public func overlayPreferenceValue<K: PreferenceKey, V: View>(
        _ key: K.Type = K.self, alignment: Alignment = .center, @ViewBuilder _ transform: @escaping (K.Value) -> V
    ) -> some View {
        modifier(_PreferenceLayerModifier<K, V>(alignment: alignment, isOverlay: true, layer: transform))
    }

    /// Puts what `transform` makes of the value of `key` in this view behind it
    /// (`SwiftUI.View.backgroundPreferenceValue(_:alignment:_:)`).
    nonisolated public func backgroundPreferenceValue<K: PreferenceKey, V: View>(
        _ key: K.Type = K.self, alignment: Alignment = .center, @ViewBuilder _ transform: @escaping (K.Value) -> V
    ) -> some View {
        modifier(_PreferenceLayerModifier<K, V>(alignment: alignment, isOverlay: false, layer: transform))
    }
}
