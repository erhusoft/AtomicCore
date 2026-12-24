/// The colors the controls are drawn with, for a color scheme. Text takes its own from the system.
public struct _ControlPalette: Sendable {
    private let isDark: Bool
    private let tint: Color?

    public init(_ scheme: ColorScheme, tint: Color? = nil) {
        isDark = scheme == .dark
        self.tint = tint?.resolved(isDark: scheme == .dark)
    }

    /// What marks a control that is on or chosen: the tint set with `tint(_:)`, or the system blue.
    public var accent: Color { tint ?? Color.accentColor.resolved(isDark: isDark) }

    private func gray(_ light: Double, _ dark: Double) -> Color {
        Color(white: isDark ? dark : light)
    }

    /// Behind the text of a field or an editor.
    public var field: Color { gray(0.98, 0.11) }
    public var fieldBorder: Color { gray(0.82, 0.36) }
    /// A button or a box to tick.
    public var button: Color { gray(1, 0.33) }
    public var pressedButton: Color { gray(0.90, 0.42) }
    public var buttonBorder: Color { gray(0.80, 0.42) }
    /// A control that stands out less, such as the button of a menu.
    public var subtle: Color { gray(0.94, 0.28) }
    public var subtleBorder: Color { gray(0.78, 0.42) }
    /// What segments, tabs and tracks lie on, and the segment chosen.
    public var track: Color { gray(0.90, 0.22) }
    public var segment: Color { gray(1, 0.42) }
    /// The empty part of a slider, a switch or a progress bar.
    public var emptyTrack: Color { gray(0.82, 0.35) }
    /// A sheet or an alert.
    public var card: Color { gray(1, 0.21) }
    public var separator: Color { gray(0.85, 0.30) }
    public var secondaryText: Color { gray(0.45, 0.65) }
    /// Behind the selected characters of a text.
    public var selection: Color {
        isDark ? Color(red: 0.16, green: 0.34, blue: 0.6) : Color(red: 0.7, green: 0.84, blue: 1)
    }
    /// Behind a selected row.
    public var rowSelection: Color {
        isDark ? Color(red: 0.15, green: 0.31, blue: 0.55) : Color(red: 0.8, green: 0.88, blue: 1)
    }
    /// The text or the filling of what destroys something.
    public var destructive: Color {
        isDark ? Color(red: 1, green: 0.41, blue: 0.38) : Color(red: 0.85, green: 0.1, blue: 0.1)
    }
    /// The bar that shows how far a text has been scrolled.
    public var indicator: Color { Color(white: isDark ? 1 : 0, opacity: 0.25) }
}

/// Builds a view with the colors of the color scheme around it.
public struct _WithControlPalette<Content: View>: _RemoveGlobalActorIsolation, View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\._tint) private var tint
    @Environment(\._systemAccent) private var accent
    private let content: (_ControlPalette) -> Content

    public init(@ViewBuilder content: @escaping (_ControlPalette) -> Content) {
        self.content = content
    }

    public var body: some View {
        content(_ControlPalette(scheme, tint: tint ?? accent))
    }
}

private struct TintKey: EnvironmentKey {
    static let defaultValue: AnyShapeStyle? = nil
}

extension EnvironmentValues {
    /// The color set with `tint(_:)` for the controls inside, if any.
    public var _tint: Color? {
        get {
            guard let style = self[TintKey.self]?.resolved(in: self) else { return nil }
            if let color = style.color { return color }
            // A control drawn with one color takes the first one of a gradient.
            var first: Color?
            _ = style.gradient?.mappingStops { first = $0.first?.color; return $0 }
            return first
        }
        set { self[TintKey.self] = newValue.map { AnyShapeStyle($0) } }
    }

    /// The style set with `tint(_:)`, as it was given.
    var _tintStyle: AnyShapeStyle? {
        get { self[TintKey.self] }
        set { self[TintKey.self] = newValue }
    }
}

nonisolated extension View {
    /// Sets the color that controls inside this view use to stand out, such as an on switch or a progress bar; `nil`
    /// goes back to the system color (`SwiftUI.View.tint(_:)`).
    nonisolated public func tint(_ tint: Color?) -> some View {
        environment(\._tint, tint)
    }

    /// Sets the style that what stands out inside this view is drawn with.
    @_disfavoredOverload
    nonisolated public func tint<S: ShapeStyle>(_ tint: S?) -> some View {
        environment(\._tintStyle, tint.map { AnyShapeStyle($0) })
    }

    /// Sets the accent color of the controls within; the older name of `tint(_:)`
    /// (`SwiftUI.View.accentColor(_:)`).
    nonisolated public func accentColor(_ accentColor: Color?) -> some View {
        tint(accentColor)
    }
}
