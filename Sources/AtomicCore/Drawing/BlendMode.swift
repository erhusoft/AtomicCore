import Foundation
import AtomicGraph
import enum AtomicRender.RenderBlendMode

/// Modes for compositing overlapping visual content (`SwiftUI.BlendMode`).
public enum BlendMode: String, CaseIterable, Hashable, Sendable {
    case normal
    case multiply
    case screen
    case overlay
    case darken
    case lighten
    case colorDodge
    case colorBurn
    case softLight
    case hardLight
    case difference
    case exclusion
    case hue
    case saturation
    case color
    case luminosity
    case sourceAtop
    case destinationOver
    case destinationOut
    case plusDarker
    case plusLighter
}

extension BlendMode {
    var rendered: RenderBlendMode { RenderBlendMode(rawValue: rawValue) ?? .normal }
}

/// Modes for rendering color content (`SwiftUI.ColorRenderingMode`).
public enum ColorRenderingMode: CaseIterable, Hashable, Sendable {
    case nonLinear
    case linear
    case extendedLinear
}

nonisolated extension View {
    /// Sets the blend mode for compositing this view with its overlapping content.
    public func blendMode(_ blendMode: BlendMode) -> some View {
        modifier(_BlendModeModifier(blendMode: blendMode))
    }

    /// Sets the color rendering mode for this view.
    public func colorRenderingMode(_ mode: ColorRenderingMode) -> some View {
        modifier(_ColorRenderingModeModifier(mode: mode))
    }
}

private struct _BlendModeModifier: _RemoveGlobalActorIsolation, ViewModifier {
    let blendMode: BlendMode

    func body(content: Content) -> some View {
        content
    }

    nonisolated static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, in: inputs) { child in
            // Also the normal one, that keeps its content from the one further out.
            let mode = value.value.blendMode
            return child.surrounded(identity: displayIdentity(value.id)) { (.beginBlend(mode.rendered), $0) }
        }
        return outputs
    }
}

private struct ColorRenderingModeKey: EnvironmentKey {
    static let defaultValue: ColorRenderingMode = .nonLinear
}

extension EnvironmentValues {
    @_spi(Host) public var _colorRenderingMode: ColorRenderingMode {
        get { self[ColorRenderingModeKey.self] }
        set { self[ColorRenderingModeKey.self] = newValue }
    }
}

private struct _ColorRenderingModeModifier: _RemoveGlobalActorIsolation, ViewModifier {
    let mode: ColorRenderingMode

    func body(content: Content) -> some View {
        content.environment(\._colorRenderingMode, mode)
    }
}
