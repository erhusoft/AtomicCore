import AtomicGraph

/// What a view wants to hear about its life. It travels in the display list, so the host learns that the view is there
/// from the drawing, and that it is gone when it stops being drawn.
public final class LifecycleMarker: Equatable, @unchecked Sendable {
    /// Created once per view, so that it tells one view from another across renders.
    final class Identity {}

    enum Event {
        case appear(() -> Void)
        case disappear(() -> Void)
        /// `value` is compared with the one seen before; `action` gets the old and the new one.
        case change(value: Any, initial: Bool, isSame: (Any) -> Bool, action: (Any, Any) -> Void)
        /// A task that runs while the view is there and starts again when `id` changes.
        case task(id: Any, isSame: (Any) -> Bool, priority: TaskPriority, action: TaskAction)
    }

    let identity: Identity
    let event: Event

    init(identity: Identity, event: Event) {
        self.identity = identity
        self.event = event
    }

    public static func == (lhs: LifecycleMarker, rhs: LifecycleMarker) -> Bool {
        lhs === rhs
    }
}

/// The closure of a `task`, usually one that captures its view. It is only ever run on the main actor, which is what
/// makes it safe to hand to one.
struct TaskAction: @unchecked Sendable {
    let run: nonisolated(nonsending) () async -> Void
}

/// The modifier behind `onAppear`, `onDisappear`, `onChange` and `task`.
public struct _LifecycleModifier: ViewModifier, _AppliedOnce {
    let event: LifecycleMarker.Event

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_LifecycleModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        let identity = LifecycleMarker.Identity()
        wrapNode(&outputs, owner: inputs.owner) { child in
            let marker = LifecycleMarker(identity: identity, event: value.value.event)
            let small = displayIdentity(value.id)
            return child.redrawing { frame in
                [DisplayListItem(
                    frame: frame.origin,
                    size: frame.size,
                    version: DisplayVersion(value: 1),
                    identity: small,
                    payload: 4,
                    content: .lifecycle(marker)
                )] + child.items(in: frame)
            }
        }
        return outputs
    }
}

extension DisplayListItem {
    var isLifecycleMarker: Bool {
        if case .lifecycle? = content { return true }
        return false
    }

    /// Whether it only says something to assistive technologies.
    var isAccessibilityMarker: Bool {
        switch content {
        case .accessibility?, .accessibilityEnd?: true
        default: false
        }
    }

    /// Whether this item starts or ends an effect on the ones around it.
    var isEffect: Bool {
        if case .lifecycle? = content { return false }
        if case .overlay? = content { return false }
        return !isDrawing && !isAccessibilityMarker
    }

    /// Whether this item is something to see or touch, and not only a note about the items around it.
    var isDrawing: Bool {
        switch content {
        case .lifecycle?, .beginClip?, .beginMask?, .beginBlend?, .beginShadow?, .beginBlur?, .beginColorMatrix?, .beginGroup?, .beginOpacity?, .beginAnimation?, .beginTransition?, .beginScale?, .beginTransform?, .endEffect?, .overlay?, .accessibility?, .accessibilityEnd?: false
        default: true
        }
    }
}

extension View {
    private nonisolated func lifecycle(_ event: LifecycleMarker.Event) -> ModifiedContent<Self, _LifecycleModifier> {
        modifier(_LifecycleModifier(event: event))
    }

    /// Runs `action` when this view appears.
    nonisolated public func onAppear(perform action: (() -> Void)? = nil) -> some View {
        lifecycle(.appear(action ?? {}))
    }

    /// Runs `action` when this view goes away.
    nonisolated public func onDisappear(perform action: (() -> Void)? = nil) -> some View {
        lifecycle(.disappear(action ?? {}))
    }

    private nonisolated func changes<V: Equatable>(
        of value: V, initial: Bool, _ action: @escaping (V, V) -> Void
    ) -> ModifiedContent<Self, _LifecycleModifier> {
        lifecycle(.change(
            value: value,
            initial: initial,
            isSame: { ($0 as? V) == value },
            action: { old, new in
                if let old = old as? V, let new = new as? V { action(old, new) }
            }))
    }

    /// Runs `action` with the old and new value when `value` changes.
    nonisolated public func onChange<V: Equatable>(
        of value: V, initial: Bool = false, _ action: @escaping (_ oldValue: V, _ newValue: V) -> Void
    ) -> some View {
        changes(of: value, initial: initial, action)
    }

    /// Runs `action` when `value` changes.
    nonisolated public func onChange<V: Equatable>(
        of value: V, initial: Bool = false, _ action: @escaping () -> Void
    ) -> some View {
        changes(of: value, initial: initial) { _, _ in action() }
    }

    /// Runs `action` with the new value when `value` changes.
    nonisolated public func onChange<V: Equatable>(
        of value: V, initial: Bool = false, perform action: @escaping (_ newValue: V) -> Void
    ) -> some View {
        changes(of: value, initial: initial) { _, new in action(new) }
    }

    /// Runs an asynchronous task while this view is there.
    nonisolated public func task(
        priority: TaskPriority = .userInitiated,
        _ action: nonisolated(nonsending) @escaping () async -> Void
    ) -> some View {
        task(id: 0, priority: priority, action)
    }

    /// Runs an asynchronous task while this view is there, starting it again when `id` changes.
    nonisolated public func task<ID: Equatable>(
        id: ID,
        priority: TaskPriority = .userInitiated,
        _ action: nonisolated(nonsending) @escaping () async -> Void
    ) -> some View {
        lifecycle(.task(id: id, isSame: { ($0 as? ID) == id }, priority: priority, action: TaskAction(run: action)))
    }
}
