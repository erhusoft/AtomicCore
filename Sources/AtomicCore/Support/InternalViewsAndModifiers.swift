import Foundation

// MARK: - _AnimationView

/// An internal container view associating content with an explicit animation transaction.
public struct _AnimationView<Content: View>: _RemoveGlobalActorIsolation, View {
    public typealias Body = Content

    public let content: Content
    public let animation: Animation?

    public init(content: Content, animation: Animation?) {
        self.content = content
        self.animation = animation
    }

    public var body: Content {
        content
    }
}

// MARK: - _AppearanceActionModifier

/// An internal modifier that triggers closures when a view appears or disappears.
public struct _AppearanceActionModifier: _RemoveGlobalActorIsolation, ViewModifier, _AppliedOnce, Sendable {
    public var appear: (@Sendable () -> Void)?
    public var disappear: (@Sendable () -> Void)?

    public init(appear: (@Sendable () -> Void)? = nil, disappear: (@Sendable () -> Void)? = nil) {
        self.appear = appear
        self.disappear = disappear
    }

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _BackdropEffect

/// An internal backdrop visual effect representation.
public struct _BackdropEffect: Equatable, Sendable {
    public init() {}
}

// MARK: - _BackdropEffectPlaceholder

/// An internal placeholder representation for backdrop effects.
public struct _BackdropEffectPlaceholder: Equatable, Sendable {
    public init() {}
}

// MARK: - _BackgroundStyleModifier

/// An internal view modifier configuring a specific background style in the environment.
public struct _BackgroundStyleModifier<Style: ShapeStyle>: _RemoveGlobalActorIsolation, ViewModifier, Sendable where Style: Sendable {
    public var style: Style

    public init(style: Style) {
        self.style = style
    }

    public func body(content: Content) -> some View {
        content
    }
}
