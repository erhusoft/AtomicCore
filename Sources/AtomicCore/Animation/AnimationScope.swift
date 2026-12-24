import AtomicGraph

/// The animation that `animation(_:)` and `animation(_:value:)` give to what they surround. It travels in the display
/// list, so the animator sees which items are inside.
public final class AnimationScope: Equatable, @unchecked Sendable {
    /// Created once per view, so that it tells one view from another across renders.
    final class Identity {}

    let identity: Identity
    let animation: Animation?
    /// The value watched, or `nil` to apply the animation to every change.
    let value: Any?
    let isSame: (Any) -> Bool
    /// Set by `transaction(_:)`: makes the animation inside from the one that comes from outside, in place of
    /// `animation`.
    /// What a `transaction` modifier makes of the transaction around it.
    let transform: ((Transaction) -> Animation?)?
    /// Set on the scope of what `animation(_:body:)` and `transaction(_:body:)` put on a view, and on the view inside,
    /// which keeps the animation from outside.
    var role = Role.all

    enum Role { case all, effects, content }

    init(identity: Identity, animation: Animation?, value: Any?, isSame: @escaping (Any) -> Bool,
         transform: ((Transaction) -> Animation?)? = nil) {
        self.identity = identity
        self.animation = animation
        self.value = value
        self.isSame = isSame
        self.transform = transform
    }

    public static func == (lhs: AnimationScope, rhs: AnimationScope) -> Bool {
        lhs === rhs
    }
}

/// Surrounds the content of `outputs` with a scope made from the modifier's current value.
private func addScope(
    to outputs: inout ViewOutputs,
    inputs: ViewInputs,
    attribute: UInt64,
    scope: @escaping (AnimationScope.Identity) -> AnimationScope
) {
    let identity = AnimationScope.Identity()
    wrapNode(&outputs, in: inputs) { child in
        let scope = scope(identity)
        return child.surrounded(identity: displayIdentity(attribute)) { (.beginAnimation(scope), $0) }
    }
}

extension _ValueAnimationModifier {
    nonisolated public static func _makeView(
        modifier: _GraphValue<_ValueAnimationModifier<Value>>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        let attribute = modifier.value
        let isChanged = inputs.whenChanged { attribute.value.value }
        var outputs = body(_Graph(), inputs.surrounded {
            if !$0.disablesAnimations, isChanged() { $0.animation = attribute.value.animation }
        })
        addScope(to: &outputs, inputs: inputs, attribute: attribute.id) { identity in
            let current = attribute.value
            let value = current.value
            return AnimationScope(identity: identity, animation: current.animation, value: value) {
                ($0 as? Value) == value
            }
        }
        return outputs
    }
}

extension _AnimationModifier {
    nonisolated public static func _makeView(
        modifier: _GraphValue<_AnimationModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        let attribute = modifier.value
        var outputs = body(_Graph(), inputs.surrounded {
            if !$0.disablesAnimations { $0.animation = attribute.value.animation }
        })
        addScope(to: &outputs, inputs: inputs, attribute: attribute.id) { identity in
            AnimationScope(identity: identity, animation: attribute.value.animation, value: nil) { _ in false }
        }
        return outputs
    }
}

/// Changes the transaction of the changes to what it surrounds that come with another value.
struct _ValueTransactionScopeModifier<Value: Equatable>: _RemoveGlobalActorIsolation, ViewModifier {
    let value: Value
    let transform: (inout Transaction) -> Void

    func body(content: Content) -> some View {
        content
    }

    nonisolated static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        let attribute = modifier.value
        let isChanged = inputs.whenChanged { attribute.value.value }
        var outputs = body(_Graph(), inputs.surrounded { if isChanged() { attribute.value.transform(&$0) } })
        addScope(to: &outputs, inputs: inputs, attribute: attribute.id) { identity in
            let current = attribute.value
            return AnimationScope(identity: identity, animation: nil, value: current.value,
                                  isSame: { ($0 as? Value) == current.value }) { outside in
                var transaction = outside
                current.transform(&transaction)
                return transaction.disablesAnimations ? nil : transaction.animation
            }
        }
        return outputs
    }
}

/// Surrounds what a closure puts on a view, or the view inside, for `transaction(_:body:)`.
struct _ScopedTransactionModifier: _RemoveGlobalActorIsolation, ViewModifier {
    let transform: ((inout Transaction) -> Void)?

    func body(content: Content) -> some View {
        content
    }

    nonisolated static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        let attribute = modifier.value
        // What a view is put inside of is known when it is made, whatever its transform is later.
        var outputs = body(_Graph(), modifier.value.value.transform == nil ? inputs.outsideOfEffects()
            : inputs.surrounded(kind: .effects) { attribute.value.transform?(&$0) })
        addScope(to: &outputs, inputs: inputs, attribute: attribute.id) { identity in
            let transform = attribute.value.transform
            let scope = AnimationScope(identity: identity, animation: nil, value: nil, isSame: { _ in false }) { outside in
                var transaction = outside
                transform?(&transaction)
                return transaction.disablesAnimations ? nil : transaction.animation
            }
            scope.role = transform == nil ? .content : .effects
            return scope
        }
        return outputs
    }
}

/// A modifier that changes the transaction of the changes to what it surrounds (`SwiftUI._TransactionModifier`).
public struct _TransactionModifier: _RemoveGlobalActorIsolation, ViewModifier {
    public var transform: (inout Transaction) -> Void

    public init(transform: @escaping (inout Transaction) -> Void) {
        self.transform = transform
    }

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_TransactionModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        let attribute = modifier.value
        var outputs = body(_Graph(), inputs.surrounded { attribute.value.transform(&$0) })
        addScope(to: &outputs, inputs: inputs, attribute: attribute.id) { identity in
            let transform = attribute.value.transform
            return AnimationScope(identity: identity, animation: nil, value: nil, isSame: { _ in false }) { outside in
                var transaction = outside
                transform(&transaction)
                return transaction.disablesAnimations ? nil : transaction.animation
            }
        }
        return outputs
    }
}

extension _TransactionModifier: @unchecked Sendable {}

nonisolated extension View {
    /// Changes the transaction of the changes to this view, for instance to take the animation away with
    /// `{ $0.animation = nil }` (`SwiftUI.View.transaction(_:)`).
    nonisolated public func transaction(_ transform: @escaping (inout Transaction) -> Void)
        -> ModifiedContent<Self, _TransactionModifier> {
        modifier(_TransactionModifier(transform: transform))
    }
}
