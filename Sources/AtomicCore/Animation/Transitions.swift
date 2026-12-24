import Foundation
import struct AtomicGraphics.CGAffineTransform

// MARK: - Reading a transition's body

/// A `Transition` kept in an `AnyTransition`. The animator reads how the view looks while absent from the modifiers
/// the transition's body puts around its content.
public final class CustomTransitionBox: Equatable, @unchecked Sendable {
    private let body: @MainActor (TransitionPhase) -> any View
    private let value: Any
    private let isEqual: (Any) -> Bool

    init<T: Transition>(_ transition: T) {
        // The box is only read on the main actor, where the animator runs.
        nonisolated(unsafe) let held = transition
        body = { phase in held.body(content: PlaceholderContentView<T>(), phase: phase) }
        value = transition
        if let equatable = transition as? any Equatable {
            isEqual = { other in Self.equal(equatable, other) }
        } else {
            isEqual = { _ in false }
        }
    }

    private static func equal<E: Equatable>(_ lhs: E, _ rhs: Any) -> Bool {
        (rhs as? E) == lhs
    }

    public static func == (lhs: CustomTransitionBox, rhs: CustomTransitionBox) -> Bool {
        lhs === rhs || lhs.isEqual(rhs.value)
    }

    /// What the body does to the view while it is absent: before it arrives, or once it has left.
    func absentEffects(arriving: Bool) -> TransitionPlan {
        let phase: TransitionPhase = arriving ? .willAppear : .didDisappear
        // A body only builds a value, so it is read wherever the host draws, the main actor or not.
        return withoutActuallyEscaping({ @MainActor in TransitionPlan(effectsOf: self.body(phase), arriving: arriving) }) {
            unsafeBitCast($0, to: (() -> TransitionPlan).self)()
        }
    }
}

extension TransitionPlan {
    /// The effects of the modifiers around `view`: opacity, offset, scale, blur and the transitions' own edge shifts.
    /// Any other modifier is not animated.
    init(effectsOf view: Any, arriving: Bool) {
        self.init()
        var pending: [Any] = [view]
        while let next = pending.popLast() {
            let children = Mirror(reflecting: next).children
            var content: Any?
            var modifier: Any?
            for child in children {
                if child.label == "content" { content = child.value }
                if child.label == "modifier" { modifier = child.value }
            }
            if let modifier {
                switch modifier {
                case let effect as _OpacityEffect: opacity *= effect.opacity
                case let effect as _OffsetEffect:
                    offsetX += effect.offset.width
                    offsetY += effect.offset.height
                case let effect as _ScaleEffect:
                    let factor = Double(effect.scale.width)
                    // Scaling about another point is scaling about the middle and moving.
                    shiftX += (1 - factor) * (effect.anchor.x - 0.5)
                    shiftY += (1 - factor) * (effect.anchor.y - 0.5)
                    scale *= factor
                case let effect as _BlurEffect: blur += Double(effect.radius)
                case let effect as _TransitionEdgeShift:
                    shiftX += effect.x
                    shiftY += effect.y
                case let effect as _AppliedTransition: merge(TransitionPlan(effect.transition, arriving: arriving))
                case let composed as any ViewModifier:
                    // What a modifier of the app does is in its body.
                    if let body = Self.body(of: composed) { pending.append(body) }
                default: break
                }
                if let content { pending.append(content) }
                continue
            }
            // A body that differs by phase holds the branch it took.
            if let storage = children.first(where: { $0.label == "storage" })?.value,
               let branch = Mirror(reflecting: storage).children.first?.value {
                pending.append(branch)
            }
        }
    }
}

extension TransitionPlan {
    private static func body<M: ViewModifier>(of modifier: M) -> Any? {
        guard M.Body.self != Never.self else { return nil }
        // A body only builds a value, so it is read wherever the host draws.
        nonisolated(unsafe) let modifier = modifier
        return withoutActuallyEscaping({ @MainActor in modifier.body(content: _ViewModifier_Content<M>()) as Any }) {
            unsafeBitCast($0, to: (() -> Any).self)()
        }
    }
}

/// Moves a view by a part of its own size, as the edge transitions do while the view is absent.
public struct _TransitionEdgeShift: GeometryEffect, Equatable {
    var x: Double
    var y: Double

    init(edge: Edge, amount: Double) {
        switch edge {
        case .top: (x, y) = (0, -amount)
        case .bottom: (x, y) = (0, amount)
        case .leading: (x, y) = (-amount, 0)
        case .trailing: (x, y) = (amount, 0)
        }
    }

    public var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(first: x, second: y) }
        set { (x, y) = (newValue.first, newValue.second) }
    }

    public func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(affine: .init(translationX: size.width * x, y: size.height * y))
    }
}

/// Applies an `AnyTransition` as it looks in one phase.
public struct _AppliedTransition: _RemoveGlobalActorIsolation, ViewModifier {
    let transition: AnyTransition
    let phase: TransitionPhase

    public func body(content: Content) -> some View {
        let plan = TransitionPlan(transition, arriving: phase == .willAppear)
        let absent = phase.isIdentity ? 0.0 : 1.0
        content
            .scaleEffect(1 + (plan.scale - 1) * absent)
            .modifier(_TransitionShift(x: plan.shiftX * absent, y: plan.shiftY * absent))
            .offset(x: plan.offsetX * absent, y: plan.offsetY * absent)
            .opacity(1 + (plan.opacity - 1) * absent)
    }
}

/// Moves a view by a part of its size along both axes.
private struct _TransitionShift: GeometryEffect {
    var x: Double
    var y: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(first: x, second: y) }
        set { (x, y) = (newValue.first, newValue.second) }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(affine: .init(translationX: size.width * x, y: size.height * y))
    }
}

// MARK: - The transitions

extension IdentityTransition: Transition {
    public func body(content: Content, phase: TransitionPhase) -> some View {
        content
    }
}

extension OpacityTransition: Transition {
    public func body(content: Content, phase: TransitionPhase) -> some View {
        content.opacity(phase.isIdentity ? 1 : 0)
    }
}

extension MoveTransition: Transition {
    public func body(content: Content, phase: TransitionPhase) -> some View {
        content.modifier(_TransitionEdgeShift(edge: edge, amount: phase.isIdentity ? 0 : 1))
    }
}

extension SlideTransition: Transition {
    /// It arrives from `edge` and leaves by the opposite one.
    public func body(content: Content, phase: TransitionPhase) -> some View {
        let side = phase == .didDisappear ? edge.opposite : edge
        return content.modifier(_TransitionEdgeShift(edge: side, amount: phase.isIdentity ? 0 : 1))
    }
}

extension PushTransition: Transition {
    /// It arrives from `edge`, pushing out what leaves toward the opposite one, both fading.
    public func body(content: Content, phase: TransitionPhase) -> some View {
        let side = phase == .didDisappear ? edge.opposite : edge
        return content
            .modifier(_TransitionEdgeShift(edge: side, amount: phase.isIdentity ? 0 : 1))
            .opacity(phase.isIdentity ? 1 : 0)
    }
}

extension ScaleTransition: Transition {
    public func body(content: Content, phase: TransitionPhase) -> some View {
        content.scaleEffect(phase.isIdentity ? 1 : scale, anchor: anchor)
    }
}

extension OffsetTransition: Transition {
    public func body(content: Content, phase: TransitionPhase) -> some View {
        content.offset(phase.isIdentity ? .zero : LayoutSize(width: offset.width, height: offset.height))
    }
}

extension BlurReplaceTransition: Transition {
    public func body(content: Content, phase: TransitionPhase) -> some View {
        // What comes grows to its size; what goes gets smaller, or goes on growing.
        let away = phase == .didDisappear && configuration == .upUp ? 1.1 : 0.9
        return content
            .scaleEffect(phase.isIdentity ? 1 : away)
            .blur(radius: phase.isIdentity ? 0 : radius)
            .opacity(phase.isIdentity ? 1 : 0)
    }
}

extension AsymmetricTransition: Transition {
    public func body(content: Content, phase: TransitionPhase) -> some View {
        content.modifier(_AppliedTransition(transition: phase == .didDisappear ? removal : insertion, phase: phase))
    }
}

extension Edge {
    var opposite: Edge {
        switch self {
        case .top: .bottom
        case .bottom: .top
        case .leading: .trailing
        case .trailing: .leading
        }
    }
}

// MARK: - Using transitions

nonisolated extension Transition {
    /// This transition with `animation`.
    public func animation(_ animation: Animation?) -> some Transition {
        ErasedTransition(transition: AnyTransition(self).animation(animation))
    }

    /// This transition and `other` at once.
    public func combined<T: Transition>(with other: T) -> some Transition {
        ErasedTransition(transition: AnyTransition(self).combined(with: AnyTransition(other)))
    }

    /// Applies the look of this transition in `phase` to a view.
    public func apply<V: View>(content: V, phase: TransitionPhase) -> some View {
        content.modifier(_AppliedTransition(transition: AnyTransition(self), phase: phase))
    }
}

/// A transition made from the ones it combines.
struct ErasedTransition: _RemoveGlobalActorIsolation, Transition {
    let transition: AnyTransition

    func body(content: Content, phase: TransitionPhase) -> some View {
        content.modifier(_AppliedTransition(transition: transition, phase: phase))
    }
}

extension AnyTransition {
    /// A transition that does what `transition` says in its body (`SwiftUI.AnyTransition.init(_:)`).
    public init<T: Transition>(_ transition: T) {
        if let asymmetric = transition as? AsymmetricTransition {
            self = .asymmetric(insertion: asymmetric.insertion, removal: asymmetric.removal)
        } else if let erased = transition as? ErasedTransition {
            self = erased.transition
        } else if transition is IdentityTransition {
            self = .identity
        } else {
            self.init(effect: .custom(CustomTransitionBox(transition)))
        }
    }
}

nonisolated extension View {
    /// Has the view come and go as `transition` says (`SwiftUI.View.transition(_:)`).
    nonisolated public func transition<T: Transition>(_ transition: T) -> ModifiedContent<Self, _TransitionModifier> {
        self.transition(AnyTransition(transition))
    }
}

nonisolated extension Transition where Self == OpacityTransition {
    /// Fades the view in and out.
    public static var opacity: OpacityTransition { OpacityTransition() }
}

nonisolated extension Transition where Self == IdentityTransition {
    /// Shows and hides the view at once.
    public static var identity: IdentityTransition { IdentityTransition() }
}

nonisolated extension Transition where Self == MoveTransition {
    /// Moves the view in from and out to `edge`.
    public static func move(edge: Edge) -> MoveTransition { MoveTransition(edge: edge) }
}

nonisolated extension Transition where Self == SlideTransition {
    /// Slides the view in from the leading edge and out by the trailing one.
    public static var slide: SlideTransition { SlideTransition() }
}

nonisolated extension Transition where Self == PushTransition {
    /// Pushes the view in from `edge`.
    public static func push(from edge: Edge) -> PushTransition { PushTransition(edge: edge) }
}

nonisolated extension Transition where Self == ScaleTransition {
    /// Scales the view from nothing.
    public static var scale: ScaleTransition { ScaleTransition(0) }

    /// Scales the view from `scale`.
    public static func scale(_ scale: Double, anchor: UnitPoint = .center) -> ScaleTransition {
        ScaleTransition(scale, anchor: anchor)
    }
}

nonisolated extension Transition where Self == OffsetTransition {
    /// Moves the view in from and out to `offset` points away.
    public static func offset(_ offset: CGSize) -> OffsetTransition { OffsetTransition(offset) }

    /// Moves the view in from and out to the given distance away.
    public static func offset(x: CGFloat = 0, y: CGFloat = 0) -> OffsetTransition { OffsetTransition(x: x, y: y) }
}

nonisolated extension Transition where Self == BlurReplaceTransition {
    /// Blurs and fades the view in and out.
    public static var blurReplace: BlurReplaceTransition { BlurReplaceTransition(configuration: .downUp) }

    /// Blurs and fades the view in and out, growing and shrinking as `configuration` says.
    public static func blurReplace(_ configuration: BlurReplaceTransition.Configuration = .downUp) -> Self {
        Self(configuration: configuration)
    }
}
