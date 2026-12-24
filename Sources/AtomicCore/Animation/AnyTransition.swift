import AtomicGraph
import struct AtomicGraphics.CGSize
import Foundation

/// A type-erased transition that controls how a view enters or leaves the screen (`SwiftUI.AnyTransition`).
public struct AnyTransition: Equatable, Sendable {
    public enum Effect: Equatable, Sendable {
        case identity
        case opacity
        case move(Edge)
        case scale(Double)
        case slide
        indirect case asymmetric(insertion: AnyTransition, removal: AnyTransition)
        indirect case combined(AnyTransition, AnyTransition)
        indirect case animated(AnyTransition, Animation)
        /// A `Transition`, which says with its body how the view looks in each phase.
        case custom(CustomTransitionBox)
    }

    public let effect: Effect

    public init(effect: Effect) {
        self.effect = effect
    }

    /// The identity transition, which provides no visual effect.
    public static let identity = AnyTransition(effect: .identity)

    /// A transition from transparent to opaque on insertion, and vice versa on removal.
    public static let opacity = AnyTransition(effect: .opacity)

    /// A transition that moves the view from or toward the specified edge.
    public static func move(edge: Edge) -> AnyTransition {
        AnyTransition(effect: .move(edge))
    }

    /// A transition that scales the view.
    public static func scale(scale: Double = 0.0) -> AnyTransition {
        AnyTransition(effect: .scale(scale))
    }

    /// A transition that scales the view.
    public static var scale: AnyTransition {
        .scale()
    }

    /// A transition that slides the view in from the leading edge and out toward the trailing edge.
    public static let slide = AnyTransition(effect: .slide)

    /// A composite transition that uses different transitions for insertion and removal.
    public static func asymmetric(insertion: AnyTransition, removal: AnyTransition) -> AnyTransition {
        AnyTransition(effect: .asymmetric(insertion: insertion, removal: removal))
    }

    /// Combines this transition with another transition.
    public func combined(with other: AnyTransition) -> AnyTransition {
        AnyTransition(effect: .combined(self, other))
    }

    /// A transition that moves the view by `offset` while it is absent.
    public static func offset(_ offset: AtomicGraphics.CGSize.PlatformValue) -> AnyTransition {
        AnyTransition(OffsetTransition(offset))
    }

    /// A transition that moves the view by `x` and `y` while it is absent.
    public static func offset(x: CGFloat = 0, y: CGFloat = 0) -> AnyTransition { AnyTransition(OffsetTransition(x: x, y: y)) }

    /// A transition that scales the view about `anchor`.
    public static func scale(scale: Double = 0, anchor: UnitPoint) -> AnyTransition {
        AnyTransition(ScaleTransition(scale, anchor: anchor))
    }

    /// A transition that brings the view in from `edge`, and out by the opposite one, fading.
    public static func push(from edge: Edge) -> AnyTransition { AnyTransition(PushTransition(edge: edge)) }

    /// A transition from the look `active` gives the view to the one `identity` gives it.
    public static func modifier<E: ViewModifier>(active: E, identity: E) -> AnyTransition {
        AnyTransition(ModifierTransition(active: active, identity: identity))
    }

    /// Attaches an animation to this transition.
    public func animation(_ animation: Animation?) -> AnyTransition {
        if let anim = animation {
            return AnyTransition(effect: .animated(self, anim))
        } else {
            return self
        }
    }
}

/// A transition between two modifiers of the same type.
struct ModifierTransition<Modifier: ViewModifier>: _RemoveGlobalActorIsolation, Transition, @unchecked Sendable {
    let active: Modifier
    let identity: Modifier

    func body(content: Content, phase: TransitionPhase) -> some View {
        content.modifier(phase.isIdentity ? identity : active)
    }
}

/// A key for transition traits.
public struct TransitionTraitKey: PreferenceKey {
    public static let defaultValue: AnyTransition = .identity

    public static func reduce(value: inout AnyTransition, nextValue: () -> AnyTransition) {
        value = nextValue()
    }
}

/// A modifier that writes transition traits to a view.
public struct _TransitionModifier: _RemoveGlobalActorIsolation, ViewModifier {
    public let transition: AnyTransition

    public init(transition: AnyTransition) {
        self.transition = transition
    }

    public func body(content: Content) -> some View {
        content
    }
}

/// A modifier that applies an animation when a monitored value changes (`SwiftUI._ValueAnimationModifier`).
public struct _ValueAnimationModifier<Value: Equatable>: _RemoveGlobalActorIsolation, ViewModifier {
    public let animation: Animation?
    public let value: Value

    public init(animation: Animation?, value: Value) {
        self.animation = animation
        self.value = value
    }

    public func body(content: Content) -> some View {
        content
    }
}

nonisolated extension View {
    /// Associates a transition with the view.
    public func transition(_ t: AnyTransition) -> ModifiedContent<Self, _TransitionModifier> {
        modifier(_TransitionModifier(transition: t))
    }

    /// Applies the given animation to this view when the specified value changes.
    public func animation<V: Equatable>(_ animation: Animation?, value: V) -> ModifiedContent<Self, _ValueAnimationModifier<V>> {
        modifier(_ValueAnimationModifier(animation: animation, value: value))
    }
}
