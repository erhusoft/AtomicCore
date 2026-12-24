import Foundation

// MARK: - _ForegroundStyleModifier

/// An internal view modifier applying a single primary foreground style.
public struct _ForegroundStyleModifier<Style: ShapeStyle>: _RemoveGlobalActorIsolation, ViewModifier, Sendable where Style: Sendable {
    public var style: Style

    public init(style: Style) {
        self.style = style
    }

    public func body(content: Content) -> some View {
        content
    }
}

extension _ForegroundStyleModifier: Equatable where Style: Equatable {}

// MARK: - _ForegroundStyleModifier2

/// An internal view modifier applying primary and secondary foreground styles.
public struct _ForegroundStyleModifier2<Primary: ShapeStyle, Secondary: ShapeStyle>: _RemoveGlobalActorIsolation, ViewModifier, Sendable where Primary: Sendable, Secondary: Sendable {
    public var primary: Primary
    public var secondary: Secondary

    public init(primary: Primary, secondary: Secondary) {
        self.primary = primary
        self.secondary = secondary
    }

    public func body(content: Content) -> some View {
        content
    }
}

extension _ForegroundStyleModifier2: Equatable where Primary: Equatable, Secondary: Equatable {}

// MARK: - _ForegroundStyleModifier3

/// An internal view modifier applying primary, secondary, and tertiary foreground styles.
public struct _ForegroundStyleModifier3<Primary: ShapeStyle, Secondary: ShapeStyle, Tertiary: ShapeStyle>: _RemoveGlobalActorIsolation, ViewModifier, Sendable where Primary: Sendable, Secondary: Sendable, Tertiary: Sendable {
    public var primary: Primary
    public var secondary: Secondary
    public var tertiary: Tertiary

    public init(primary: Primary, secondary: Secondary, tertiary: Tertiary) {
        self.primary = primary
        self.secondary = secondary
        self.tertiary = tertiary
    }

    public func body(content: Content) -> some View {
        content
    }
}

extension _ForegroundStyleModifier3: Equatable where Primary: Equatable, Secondary: Equatable, Tertiary: Equatable {}

// MARK: - _ForegroundLayerViewModifier

/// An internal view modifier marking content as a foreground layer.
public struct _ForegroundLayerViewModifier: _RemoveGlobalActorIsolation, ViewModifier, Equatable, Sendable {
    public init() {}

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _GrayscaleEffect

/// An internal view modifier applying a grayscale color effect.
public struct _GrayscaleEffect: _ColorMatrixModifier, Equatable, Sendable {
    public var amount: Double

    public init(amount: Double) {
        self.amount = amount
    }

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _LuminanceToAlphaEffect

/// An internal view modifier mapping luminance to alpha transparency.
public struct _LuminanceToAlphaEffect: _ColorMatrixModifier, Equatable, Sendable {
    public init() {}

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _SaturationEffect

/// An internal view modifier adjusting color saturation.
public struct _SaturationEffect: _ColorMatrixModifier, Equatable, Sendable {
    public var amount: Double

    public init(amount: Double) {
        self.amount = amount
    }

    public func body(content: Content) -> some View {
        content
    }
}
