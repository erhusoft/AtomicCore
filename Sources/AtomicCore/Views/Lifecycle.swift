import AtomicGraph

/// What a view wants to hear about its life. It travels in the display list, so the host learns that the view is there
/// from the drawing, and that it is gone when it stops being drawn.
public final class LifecycleMarker: Equatable, @unchecked Sendable {
    /// Created once per view, so that it tells one view from another across renders.
    final class Identity {
        private let scope: LifecycleScope?
        private let order: Int
        /// The container that the view is an element of, or a view around some of them.
        private let container: LifecycleContainer?

        /// The elements that the view is around, when they are several or may be none.
        private var elements: [(scope: LifecycleScope?, written: LifecycleScope?, order: Int)] = []
        private var varies = false
        /// The last value seen by `onChange`, retained on the identity so a reused lazy subgraph still notices changes
        /// that happened while it was detached [O: AtomicUI/Probes, `random-identity`].
        var lastValue: Any?

        init(in inputs: ViewInputs) {
            scope = inputs.scope
            container = inputs.container
            order = inputs.base.host?.nextSerial() ?? 0
        }

        /// Whether the view is an element of a container. Those hear that they appear and go away after the views that are
        /// not, as a view around several hears of it only once.
        var isElement: Bool { container != nil }

        /// Whether there is any view. An element that stands for none does not appear.
        var isThere: Bool {
            guard varies, isElement else { return true }
            // They come and go without a change of the node.
            Graph.noteRead()
            return elements.contains { $0.written?.departed == nil }
        }

        func noteElement(in scope: LifecycleScope?, written: LifecycleScope?, order: Int) {
            container?.group?.noteElement(in: scope, written: written, order: order)
            if elements.count > 8, elements.count.nonzeroBitCount == 1 { elements.removeAll { $0.written?.departed != nil } }
            elements.append((scope, written, order))
        }

        func noteVarying() {
            varies = true
            container?.group?.noteVarying()
        }

        /// When it hears of a change, which is noted when what is written in the container is gone over.
        var changePlace: LifecyclePlace {
            guard let container else { return LifecyclePlace(scope: scope, order: LifecycleOrder(major: order)) }
            return LifecyclePlace(scope: container.written, order: LifecycleOrder(major: container.order, minor: order))
        }

        /// When it hears that it appears, which is with the first of its elements that does: the last one.
        var appearPlace: LifecyclePlace { place(elements.last { $0.written?.departed == nil }) }

        /// When it hears that it goes away, which is with the last of its elements that does: the first one.
        var disappearPlace: LifecyclePlace { place(elements.first) }

        private func place(_ element: (scope: LifecycleScope?, written: LifecycleScope?, order: Int)?) -> LifecyclePlace {
            guard let element else { return LifecyclePlace(scope: scope, order: LifecycleOrder(major: order)) }
            return LifecyclePlace(scope: element.scope, order: LifecycleOrder(major: element.order, minor: order))
        }
    }

    enum Event {
        case appear(() -> Void)
        case disappear(() -> Void)
        /// `value` is compared with the one seen before; `action` gets the old and the new one.
        case change(value: Any, initial: Bool, isSame: (Any) -> Bool, action: (Any, Any) -> Void)
        /// A task that runs while the view is there and starts again when `id` changes.
        case task(id: Any, isSame: (Any) -> Bool, priority: TaskPriority, action: TaskAction)
    }

    let identity: Identity
    let isChange: Bool
    var event: Event
    var refresh: () -> Void = {}

    init(identity: Identity, isChange: Bool = false, event: Event) {
        self.identity = identity
        self.isChange = isChange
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

/// Updates a `LifecycleMarker`'s latest event payload during `updateOutputs` without invalidating
/// the wrapped view's layout or display list whenever a parent body re-evaluates its closures.
private struct LifecycleEventRule<M>: Rule {
    let modifier: Attribute<M>
    let marker: LifecycleMarker
    let read: (M) -> LifecycleMarker.Event

    var value: Int {
        marker.event = read(modifier.value)
        return 0
    }
}

private func makeLifecycleView<M>(
    modifier: _GraphValue<M>,
    inputs: _ViewInputs,
    isChange: Bool,
    read: @escaping (M) -> LifecycleMarker.Event,
    body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
) -> _ViewOutputs {
    // Made before what is inside, which hears of its life first.
    let identity = LifecycleMarker.Identity(in: inputs)
    var contentInputs = inputs
    contentInputs.container?.group = identity
    var outputs = body(_Graph(), contentInputs)
    let value = modifier.value
    let marker = LifecycleMarker(identity: identity, isChange: isChange, event: .appear({}))
    let small = displayIdentity(value.id)
    inputs.owner.apply {
        let updater = Attribute(LifecycleEventRule(modifier: value, marker: marker, read: read))
        updater.setFlags(GraphHost.updateOutputsFlag.rawValue)
        marker.refresh = { _ = updater.value }
    }
    wrapNode(&outputs, inputs: inputs, .first) { child, _ in
        child.redrawing { frame in
            // An element that stands for no view does not appear.
            guard isChange || identity.isThere else { return child.items(in: frame) }
            return [DisplayListItem(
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

/// The modifier behind `onAppear`, `onDisappear` and `task`.
public struct _LifecycleModifier: _RemoveGlobalActorIsolation, ViewModifier, _AppliedOnce {
    let event: LifecycleMarker.Event

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_LifecycleModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        makeLifecycleView(modifier: modifier, inputs: inputs, isChange: false, read: \.event, body: body)
    }
}

/// The modifier behind `onChange`.
public struct _ChangeLifecycleModifier: _RemoveGlobalActorIsolation, ViewModifier, _AppliedOnce {
    let event: LifecycleMarker.Event

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_ChangeLifecycleModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        makeLifecycleView(modifier: modifier, inputs: inputs, isChange: true, read: \.event, body: body)
    }
}

extension DisplayListItem {
    var isLifecycleMarker: Bool {
        if case .lifecycle? = content { return true }
        return false
    }

    /// Whether it is what sees a value change.
    var isChangeMarker: Bool {
        if case let .lifecycle(marker)? = content { return marker.isChange }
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
        case .lifecycle?, .beginClip?, .beginMask?, .beginBlend?, .beginShadow?, .beginBlur?, .beginColorMatrix?, .beginFilter?, .beginGroup?, .beginOpacity?, .beginAnimation?, .beginTransition?, .beginScale?, .beginTransform?, .endEffect?, .overlay?, .accessibility?, .accessibilityEnd?: false
        default: true
        }
    }
}

nonisolated extension View {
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
    ) -> ModifiedContent<Self, _ChangeLifecycleModifier> {
        modifier(_ChangeLifecycleModifier(event: .change(
            value: value,
            initial: initial,
            isSame: { ($0 as? V) == value },
            action: { old, new in
                if let old = old as? V, let new = new as? V { action(old, new) }
            })))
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
