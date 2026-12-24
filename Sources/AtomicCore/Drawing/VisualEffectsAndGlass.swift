import Foundation

/// A shape style that sets the foreground color or style of views (`SwiftUI.ForegroundStyle`).
public struct ForegroundStyle: ShapeStyle, Sendable {
    /// The style it stands for, or `nil` for the one of the environment.
    let style: AnyShapeStyle?

    public init() {
        self.style = nil
    }

    public init<S: ShapeStyle>(_ style: S) {
        self.style = AnyShapeStyle(style)
    }

    public static let foreground = ForegroundStyle()
}

/// An empty visual effect that performs no visual mutation (`SwiftUI.EmptyVisualEffect`).
public struct EmptyVisualEffect: Equatable, Sendable {
    public init() {}
}

/// A matrix that maps a color's red, green, blue and alpha to new ones (`SwiftUI.ColorMatrix`).
///
/// Each row gives one output component: the dot product of its first four numbers with the input red, green, blue
/// and alpha, plus its fifth.
public struct ColorMatrix: Equatable, Hashable, Sendable {
    public var r1: Float = 1, r2: Float = 0, r3: Float = 0, r4: Float = 0, r5: Float = 0
    public var g1: Float = 0, g2: Float = 1, g3: Float = 0, g4: Float = 0, g5: Float = 0
    public var b1: Float = 0, b2: Float = 0, b3: Float = 1, b4: Float = 0, b5: Float = 0
    public var a1: Float = 0, a2: Float = 0, a3: Float = 0, a4: Float = 1, a5: Float = 0

    /// The matrix that leaves colors as they are.
    public init() {}

    /// The matrix with the rows of the internal color matrix.
    var internalMatrix: _ColorMatrix {
        func row(_ v: [Float]) -> [Double] { v.map(Double.init) }
        return _ColorMatrix(rows: [row([r1, r2, r3, r4, r5]), row([g1, g2, g3, g4, g5]),
                                   row([b1, b2, b3, b4, b5]), row([a1, a2, a3, a4, a5])])
    }
}

/// A transition that blurs and replaces content (`SwiftUI.BlurReplaceTransition`).
public struct BlurReplaceTransition: Equatable, Sendable {
    /// The way the views go as one replaces the other (`SwiftUI.BlurReplaceTransition.Configuration`).
    public struct Configuration: Equatable, Sendable {
        let isDownUp: Bool
        /// The one that goes gets smaller and the one that comes grows to its size.
        public static let downUp = Configuration(isDownUp: true)
        /// Both get bigger.
        public static let upUp = Configuration(isDownUp: false)
    }

    public var radius: Double
    public var configuration: Configuration

    public init(radius: Double = 10) {
        self.radius = radius
        configuration = .downUp
    }

    public init(configuration: Configuration) {
        radius = 7
        self.configuration = configuration
    }
}

/// The look of a Liquid Glass surface (`SwiftUI.Glass`).
public struct Glass: Hashable, Sendable {
    enum Variant: Hashable, Sendable { case regular, clear, identity }

    var variant: Variant
    /// The color mixed into the glass, if any.
    public internal(set) var tint: Color?
    /// Whether the glass reacts to touches and the pointer.
    public internal(set) var isInteractive: Bool

    init(_ variant: Variant, tint: Color? = nil, isInteractive: Bool = false) {
        self.variant = variant
        self.tint = tint
        self.isInteractive = isInteractive
    }

    /// The standard glass.
    public static var regular: Glass { Glass(.regular) }
    /// A more transparent glass, for rich content behind it.
    public static var clear: Glass { Glass(.clear) }
    /// No glass at all: the content is drawn as it is.
    public static var identity: Glass { Glass(.identity) }

    /// This glass tinted with `color`.
    public func tint(_ color: Color?) -> Glass {
        var copy = self
        copy.tint = color
        return copy
    }

    /// This glass, reacting to interaction or not.
    public func interactive(_ isEnabled: Bool = true) -> Glass {
        var copy = self
        copy.isInteractive = isEnabled
        return copy
    }
}

/// The default shape used for glass effects (`SwiftUI.DefaultGlassEffectShape`).
public struct DefaultGlassEffectShape: Shape, Sendable {
    public init() {}

    public func path(in rect: LayoutRect) -> Path {
        RoundedRectangle(cornerRadius: 12).path(in: rect)
    }
}

extension EnvironmentValues {
    private struct ForegroundStyleKey: EnvironmentKey {
        static let defaultValue: AnyShapeStyle? = nil
    }

    /// The foreground shape style in this environment.
    public var foregroundStyle: AnyShapeStyle {
        get {
            let style = _foregroundStyle
            return style.isResolved ? style : style.resolved(in: self)
        }
        set { self[ForegroundStyleKey.self] = newValue }
    }

    /// The foreground style as it was given, the color of the text of the system when none was.
    var _foregroundStyle: AnyShapeStyle {
        get { explicitForegroundStyle ?? _defaultForegroundStyle ?? AnyShapeStyle(Color.primary) }
        set { self[ForegroundStyleKey.self] = newValue }
    }

    var explicitForegroundStyle: AnyShapeStyle? { self[ForegroundStyleKey.self] }

    private struct DefaultForegroundKey: EnvironmentKey {
        static let defaultValue: AnyShapeStyle? = nil
    }

    /// The style of what no color was given to, when it is not the one of the text of the system.
    @_spi(Host) public var _defaultForegroundStyle: AnyShapeStyle? {
        get { self[DefaultForegroundKey.self] }
        set { self[DefaultForegroundKey.self] = newValue }
    }

    /// Makes what has no color of its own fainter: that much of black or white. The secondary and the next levels stay.
    @_spi(Host) public mutating func _dimForeground(to ink: Double) {
        var style = AnyShapeStyle(Color(white: colorScheme == .dark ? 1 : 0, opacity: ink))
        style.variants = [.secondary, .tertiary, .quaternary, .quinary].map { AnyShapeStyle(Color.label($0)) }
        _defaultForegroundStyle = style
    }
}

nonisolated extension View {
    /// Sets a foreground style for this view and its child hierarchy.
    public func foregroundStyle<S: ShapeStyle>(_ style: S) -> some View {
        transformEnvironment(\._foregroundStyle) { $0 = AnyShapeStyle(style).inheriting($0).withoutForeground($0) }
    }

    /// Sets the foreground style for this view, and the one of its secondary level.
    public func foregroundStyle<S1: ShapeStyle, S2: ShapeStyle>(_ primary: S1, _ secondary: S2) -> some View {
        transformEnvironment(\._foregroundStyle) { base in
            var style = AnyShapeStyle(primary).inheriting(base).withoutForeground(base)
            style.variants = [AnyShapeStyle(secondary).inheriting(base)]
            base = style
        }
    }

    /// Sets the foreground style for this view, and the ones of its secondary and tertiary levels.
    public func foregroundStyle<S1: ShapeStyle, S2: ShapeStyle, S3: ShapeStyle>(
        _ primary: S1, _ secondary: S2, _ tertiary: S3
    ) -> some View {
        transformEnvironment(\._foregroundStyle) { base in
            var style = AnyShapeStyle(primary).inheriting(base).withoutForeground(base)
            style.variants = [AnyShapeStyle(secondary).inheriting(base), AnyShapeStyle(tertiary).inheriting(base)]
            base = style
        }
    }

    /// Sets the color of the text in this view and its child hierarchy.
    public func foregroundColor(_ color: Color?) -> some View {
        environment(\._foregroundStyle, AnyShapeStyle(color ?? .primary))
    }

    /// Sets the font of the text in this view and its child hierarchy.
    public func font(_ font: Font?) -> some View {
        environment(\.font, font)
    }
}
