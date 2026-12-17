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

    init(identity: Identity, animation: Animation?, value: Any?, isSame: @escaping (Any) -> Bool) {
        self.identity = identity
        self.animation = animation
        self.value = value
        self.isSame = isSame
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
    wrapNode(&outputs, owner: inputs.owner) { child in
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
        var outputs = body(_Graph(), inputs)
        let attribute = modifier.value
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
        var outputs = body(_Graph(), inputs)
        let attribute = modifier.value
        addScope(to: &outputs, inputs: inputs, attribute: attribute.id) { identity in
            AnimationScope(identity: identity, animation: attribute.value.animation, value: nil) { _ in false }
        }
        return outputs
    }
}
