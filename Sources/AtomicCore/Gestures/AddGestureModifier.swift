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
