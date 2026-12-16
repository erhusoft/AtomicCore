import AtomicGraph

/// A view modifier that attaches a gesture to a view.
public struct AddGestureModifier<G: Gesture>: ViewModifier {
    public var gesture: G
    public var mask: GestureMask

    public init(gesture: G, mask: GestureMask = .all) {
        self.gesture = gesture
        self.mask = mask
    }

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<AddGestureModifier<G>>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        // Only tap gestures receive events so far.
        addHitRegion(&outputs, owner: inputs.owner, source: modifier.value,
                     environment: inputs.base.environment) { modifier, identity in
            guard modifier.mask != .none, let tap = modifier.gesture as? TapActionProviding else { return nil }
            return HitRegion(id: identity, kind: .tap(count: tap.tapCount), action: tap.tapAction)
        }
        return outputs
    }
}

/// A gesture that is a tap with an action.
private protocol TapActionProviding {
    var tapCount: Int { get }
    var tapAction: () -> Void { get }
}

extension _EndedGesture: TapActionProviding where Wrapped == TapGesture {
    var tapCount: Int { gesture.count }
    var tapAction: () -> Void { { action(()) } }
}

extension View {
    /// Attaches a gesture to the view with the specified mask.
    public func gesture<G: Gesture>(_ gesture: G, including mask: GestureMask = .all) -> ModifiedContent<Self, AddGestureModifier<G>> {
        modifier(AddGestureModifier(gesture: gesture, mask: mask))
    }

    /// Adds an action to perform when this view is tapped.
    public func onTapGesture(count: Int = 1, perform action: @escaping () -> Void) -> ModifiedContent<Self, AddGestureModifier<_EndedGesture<TapGesture>>> {
        gesture(TapGesture(count: count).onEnded { _ in action() })
    }
}
