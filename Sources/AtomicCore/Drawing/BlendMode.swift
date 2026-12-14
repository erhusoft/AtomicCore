import Foundation

/// Modes for compositing overlapping visual content (`SwiftUI.BlendMode`).
public enum BlendMode: CaseIterable, Hashable, Sendable {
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

/// Modes for rendering color content (`SwiftUI.ColorRenderingMode`).
public enum ColorRenderingMode: CaseIterable, Hashable, Sendable {
    case nonLinear
    case linear
    case extendedLinear
}

extension View {
    /// Sets the blend mode for compositing this view with its overlapping content.
    public func blendMode(_ blendMode: BlendMode) -> some View {
        modifier(_BlendModeModifier(blendMode: blendMode))
    }

    /// Sets the color rendering mode for this view.
    public func colorRenderingMode(_ mode: ColorRenderingMode) -> some View {
        modifier(_ColorRenderingModeModifier(mode: mode))
    }
}

private struct _BlendModeModifier: ViewModifier {
    let blendMode: BlendMode

    func body(content: Content) -> some View {
        content
    }
}

private struct _ColorRenderingModeModifier: ViewModifier {
    let mode: ColorRenderingMode

    func body(content: Content) -> some View {
        content
    }
}
