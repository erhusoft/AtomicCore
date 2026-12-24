import Foundation
import typealias AtomicGraphics.CGFloat

// MARK: - Glass Effects

/// Groups views drawn with glass so they can blend and morph together (`SwiftUI.GlassEffectContainer`).
///
/// The content is laid out as it is; the glass shapes inside are drawn each on its own, without blending.
public struct GlassEffectContainer<Content: View>: _RemoveGlobalActorIsolation, View {
    private var graphicsSpacing: AtomicGraphics.CGFloat?
    public var content: Content

    /// How close two glass shapes get before they would blend.
    public var spacing: AtomicCore.CGFloat? {
        get { graphicsSpacing.map { AtomicCore.CGFloat($0) } }
        set { graphicsSpacing = newValue.map { AtomicGraphics.CGFloat($0) } }
    }

    public init(spacing: AtomicCore.CGFloat? = nil, @ViewBuilder content: () -> Content) {
        graphicsSpacing = spacing.map { AtomicGraphics.CGFloat($0) }
        self.content = content()
    }

    public var body: some View {
        content
    }
}

/// How glass appears and disappears (`SwiftUI.GlassEffectTransition`).
public struct GlassEffectTransition: Sendable, Equatable {
    enum Kind: Sendable, Equatable { case matchedGeometry, materialize, identity }
    let kind: Kind

    /// The glass morphs from or into the glass with the same identifier.
    public static var matchedGeometry: GlassEffectTransition { GlassEffectTransition(kind: .matchedGeometry) }
    /// The glass fades its material in or out.
    public static var materialize: GlassEffectTransition { GlassEffectTransition(kind: .materialize) }
    /// The glass appears and disappears with no animation of its own.
    public static var identity: GlassEffectTransition { GlassEffectTransition(kind: .identity) }
}

/// Draws a glass surface behind the content, in a shape.
struct GlassEffectModifier<S: Shape>: _RemoveGlobalActorIsolation, ViewModifier {
    var glass: Glass
    var shape: S
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.background {
            if glass.variant != .identity {
                let light = scheme != .dark
                let base = glass.variant == .clear ? 0.25 : 0.6
                ZStack {
                    shape.fill(light ? Color(white: 1, opacity: base) : Color(white: 0.2, opacity: base))
                    if let tint = glass.tint { shape.fill(tint.opacity(0.35)) }
                    shape.stroke(Color(white: 1, opacity: light ? 0.6 : 0.25), lineWidth: 0.5)
                }
            }
        }
    }
}

private struct GlassEffectTransitionKey: EnvironmentKey {
    static let defaultValue = GlassEffectTransition.matchedGeometry
}

extension EnvironmentValues {
    /// How the glass inside appears and disappears.
    var glassEffectTransition: GlassEffectTransition {
        get { self[GlassEffectTransitionKey.self] }
        set { self[GlassEffectTransitionKey.self] = newValue }
    }
}

nonisolated extension View {
    /// Draws Liquid Glass behind this view, in `shape` (`SwiftUI.View.glassEffect(_:in:)`). The glass is a
    /// translucent fill with a light edge; it does not blur or refract what is behind it.
    nonisolated public func glassEffect(_ glass: Glass = .regular, in shape: some Shape = DefaultGlassEffectShape()) -> some View {
        modifier(GlassEffectModifier(glass: glass, shape: shape))
    }

    /// Sets how the glass of this view appears and disappears (`SwiftUI.View.glassEffectTransition(_:)`). It is kept
    /// but not animated yet.
    nonisolated public func glassEffectTransition(_ transition: GlassEffectTransition) -> some View {
        environment(\.glassEffectTransition, transition)
    }

    /// Names the glass of this view so it can morph into glass with the same name (`SwiftUI.View.glassEffectID(_:in:)`).
    /// Glass does not morph yet, so this changes nothing drawn.
    nonisolated public func glassEffectID<ID: Hashable & Sendable>(_ id: ID?, in namespace: Namespace.ID) -> some View {
        self
    }

    /// Joins the glass of this view with other glass of the same identifier into one shape
    /// (`SwiftUI.View.glassEffectUnion(id:namespace:)`). Each glass is still drawn on its own.
    nonisolated public func glassEffectUnion<ID: Hashable & Sendable>(id: ID?, namespace: Namespace.ID) -> some View {
        self
    }
}

// MARK: - DebugReplaceableView

/// A view wrapper allowing debug inspection and view replacement (`SwiftUI.DebugReplaceableView`).
public struct DebugReplaceableView<Content: View>: _RemoveGlobalActorIsolation, View {
    public let content: Content
    public let identifier: String

    public init(content: Content, identifier: String) {
        self.content = content
        self.identifier = identifier
    }

    public var body: Content {
        content
    }
}

