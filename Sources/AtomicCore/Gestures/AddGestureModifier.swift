import AtomicGraph

/// A view modifier that attaches a gesture to a view.
public struct AddGestureModifier<G: Gesture>: ViewModifier {
    public var gesture: G
    public var mask: GestureMask
    /// How the gesture competes with the gestures of the views inside.
    var priority: HitRegion.Priority = .normal

    public init(gesture: G, mask: GestureMask = .all) {
        self.gesture = gesture
        self.mask = mask
    }

    init(gesture: G, mask: GestureMask, priority: HitRegion.Priority) {
        self.gesture = gesture
        self.mask = mask
        self.priority = priority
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
        // Gesture declarations supply portable recognition settings.
        addHitRegion(&outputs, owner: inputs.owner, source: modifier.value,
                     environment: inputs.base.environment) { modifier, identity in
            guard modifier.mask != .none else { return nil }
            if let provider = modifier.gesture as? _LongPressProviding {
                let settings = provider._longPress
                return HitRegion(id: identity,
                                 kind: .longPress(duration: settings.duration, distance: settings.distance),
                                 action: settings.action, pressing: settings.pressing, priority: modifier.priority)
            }
            guard let tap = modifier.gesture as? TapActionProviding else { return nil }
            return HitRegion(id: identity, kind: .tap(count: tap.tapCount), action: tap.tapAction,
                             priority: modifier.priority)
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

    /// Attaches a gesture that wins over the gestures of the views inside this one
    /// (`SwiftUI.View.highPriorityGesture(_:including:)`).
    public func highPriorityGesture<G: Gesture>(_ gesture: G, including mask: GestureMask = .all)
        -> ModifiedContent<Self, AddGestureModifier<G>> {
        modifier(AddGestureModifier(gesture: gesture, mask: mask, priority: .high))
    }

    /// Attaches a gesture that is recognized together with the gestures of the views inside this one
    /// (`SwiftUI.View.simultaneousGesture(_:including:)`).
    public func simultaneousGesture<G: Gesture>(_ gesture: G, including mask: GestureMask = .all)
        -> ModifiedContent<Self, AddGestureModifier<G>> {
        modifier(AddGestureModifier(gesture: gesture, mask: mask, priority: .simultaneous))
    }

    /// Adds an action to perform when this view is tapped.
    public func onTapGesture(count: Int = 1, perform action: @escaping () -> Void) -> ModifiedContent<Self, AddGestureModifier<_EndedGesture<TapGesture>>> {
        gesture(TapGesture(count: count).onEnded { _ in action() })
    }
}

/// Portable settings supplied by a long-press gesture declaration.
public struct _LongPressSettings {
    public var duration: Double
    public var distance: Double
    public var pressing: (Bool) -> Void
    public var action: () -> Void

    public init(duration: Double, distance: Double, pressing: @escaping (Bool) -> Void = { _ in },
                action: @escaping () -> Void = {}) {
        self.duration = duration
        self.distance = distance
        self.pressing = pressing
        self.action = action
    }
}

/// Connects gesture declarations to the host without a dependency on AtomicUI.
public protocol _LongPressProviding {
    var _longPress: _LongPressSettings { get }
}

extension _EndedGesture: _LongPressProviding where Wrapped: _LongPressProviding, Wrapped.Value == Bool {
    public var _longPress: _LongPressSettings {
        var settings = gesture._longPress
        let previous = settings.action
        settings.action = { previous(); action(true) }
        return settings
    }
}
