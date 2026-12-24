import Foundation

/// The color scheme of the user interface (`SwiftUI.ColorScheme`).
public enum ColorScheme: CaseIterable, Hashable, Sendable {
    /// The light color scheme.
    case light

    /// The dark color scheme.
    case dark
}

/// The contrast between the app's colors and the background (`SwiftUI.ColorSchemeContrast`).
public enum ColorSchemeContrast: CaseIterable, Hashable, Sendable {
    /// Standard contrast.
    case standard

    /// Increased contrast for better legibility.
    case increased
}

extension EnvironmentValues {
    private struct ColorSchemeKey: EnvironmentKey {
        static let defaultValue: ColorScheme = .light
    }

    private struct ColorSchemeContrastKey: EnvironmentKey {
        static let defaultValue: ColorSchemeContrast = .standard
    }

    /// The color scheme of the environment.
    public var colorScheme: ColorScheme {
        get { self[ColorSchemeKey.self] }
        set { self[ColorSchemeKey.self] = newValue }
    }

    /// The color scheme contrast of the environment.
    public var colorSchemeContrast: ColorSchemeContrast {
        get { self[ColorSchemeContrastKey.self] }
        set { self[ColorSchemeContrastKey.self] = newValue }
    }
}

nonisolated extension View {
    /// Sets the color scheme for this view and its child hierarchy.
    public func colorScheme(_ colorScheme: ColorScheme) -> some View {
        environment(\.colorScheme, colorScheme)
    }

    /// Asks the presentation this view is in, such as its window, to use `colorScheme`, or the system's for `nil`
    /// (`SwiftUI.View.preferredColorScheme(_:)`). The host sets the scheme of the whole presentation; this view and the
    /// views inside it have it at once.
    public func preferredColorScheme(_ colorScheme: ColorScheme?) -> some View {
        modifier(_PreferredColorSchemeModifier(colorScheme: colorScheme))
            .preference(key: PreferredColorSchemeKey.self, value: colorScheme)
    }
}

private struct _PreferredColorSchemeModifier: _RemoveGlobalActorIsolation, ViewModifier {
    let colorScheme: ColorScheme?

    func body(content: Content) -> some View {
        if let colorScheme = colorScheme {
            content.environment(\.colorScheme, colorScheme)
        } else {
            content
        }
    }
}
