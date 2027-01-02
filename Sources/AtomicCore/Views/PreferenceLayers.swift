import AtomicGraph

/// Reads a preference of the content and puts what it makes of it behind or in front of the content.
struct _PreferenceLayerModifier<Key: PreferenceKey, Layer: View>: _RemoveGlobalActorIsolation, ViewModifier {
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
        let preferences = outputs[ViewPreferenceOutputKey.self]
        let content = inputs.owner.apply {
            Attribute(PreferenceLayerRule<Key, Layer>(modifier: value, preferences: preferences))
        }
        let layerOutputs = inputs.layered(_GraphValue(value: content))
        let isOverlay = inputs.owner.apply { value.value.isOverlay }
        combineAllPreferences(isOverlay ? [outputs, layerOutputs] : [layerOutputs, outputs], into: &outputs, in: inputs.owner)
        let layer = layerOutputs[LayoutOutputKey.self]
        let state = PreferenceLayerState()
        wrapNode(&outputs, in: inputs) { child in
            let alignment = value.value.alignment
            return child.redrawing { frame in
                // The layer is not brought up to date before the drawing runs, but when it is read. The first time the
                // content is placed before it is read; later, as SwiftUI puts the layer in the size of the content,
                // between measuring the content (in `redrawing`) and placing it [O: AtomicUI/Probes, `order`,
                // "shown over it"].
                let isFirst = !state.hasDrawn
                state.hasDrawn = true
                let firstBase = isFirst ? child.items(in: frame) : nil
                let engine = layer?.unprefetchedValue.engine ?? .nothing()
                let size = engine.size(proposing: frame.size)
                let area = LayoutRect(x: frame.origin.x + (frame.width - size.width) * alignment.horizontal.factor,
                                      y: frame.origin.y + (frame.height - size.height) * alignment.vertical.factor,
                                      width: size.width, height: size.height)
                let base = firstBase ?? child.items(in: frame)
                let overlay = engine.items(in: area)
                return isOverlay ? base + overlay : overlay + base
            }
        }
        return outputs
    }
}

private final class PreferenceLayerState {
    var hasDrawn = false
}

private struct PreferenceLayerRule<Key: PreferenceKey, Layer: View>: Rule {
    let modifier: Attribute<_PreferenceLayerModifier<Key, Layer>>
    let preferences: Attribute<PreferenceValues>?

    var value: Layer {
        modifier.value.layer(preferences?.value[Key.self] ?? Key.defaultValue)
    }
}

nonisolated extension View {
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
