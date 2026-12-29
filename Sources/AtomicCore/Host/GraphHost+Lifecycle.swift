import AtomicGraph

/// What the host remembers about a view that asked to hear about its life.
struct LifecycleState {
    var marker: LifecycleMarker
    /// The value or task id last seen.
    var value: Any?
    var task: Task<Void, Never>?
    /// Whether there was a view, for what stays in the drawing without one.
    var hasAppeared = false
    /// Its place in the last drawing.
    var position = 0

    /// What has to be done when the view goes away.
    func end() -> (() -> Void)? {
        task?.cancel()
        if case .disappear(let action) = marker.event { return action }
        return nil
    }
}

/// Something that a view has to be told.
private struct LifecycleEvent {
    /// Whether it is told after what is not. The elements of a container hear that they appear and go away like that.
    let isLate: Bool
    let place: LifecyclePlace
    let action: () -> Void

    init(isLate: Bool, place: LifecyclePlace, action: @escaping () -> Void) {
        self.isLate = isLate
        self.place = place
        self.action = action
    }

    init(appearing identity: LifecycleMarker.Identity, action: @escaping () -> Void) {
        self.init(isLate: identity.isElement, place: identity.appearPlace, action: action)
    }
}

/// Shows the drawings of a host, with their animations.
@_spi(Host) public struct DrawingPresentation {
    /// Takes the drawing there is now, with the transaction its changes were made in.
    let show: () -> Void
    /// Whether a view that is no longer in the drawing is still on its way out.
    let isLeaving: (ObjectIdentifier) -> Bool
    /// The first and the last of those that are, numbered as they leave.
    let leaving: () -> ClosedRange<Int>?

    @_spi(Host) public init(
        show: @escaping () -> Void, isLeaving: @escaping (ObjectIdentifier) -> Bool,
        leaving: @escaping () -> ClosedRange<Int>?
    ) {
        self.show = show
        self.isLeaving = isLeaving
        self.leaving = leaving
    }
}

extension GraphHost {
    /// Tells every view that it went away, and cancels the tasks, as when the root view leaves its window or is let go.
    /// Drawing them again makes them appear again.
    @_spi(Host) public func endLifecycle() {
        flushRemovalGroups()
        guard !lifecycle.isEmpty || !leaving.isEmpty else { return }
        let ended = [Array(leaving.values), Array(lifecycle.values)].flatMap { states in
            sorted(states.map { ($0, $0.marker.identity.disappearPlace) })
        }
        lifecycle = [:]
        leaving = [:]
        Update.begin()
        for state in ended { state.end()?() }
        Update.end()
    }

    /// All the views, in the order they hear that they go away when everything does.
    private func sorted(_ states: [(LifecycleState, LifecyclePlace)]) -> [LifecycleState] {
        states.sorted { one, two in
            let (first, second) = (one.0.marker.identity.isElement, two.0.marker.identity.isElement)
            return first == second ? one.1.isBeforeForDisappear(two.1) : second
        }.map(\.0)
    }

    /// The views that went away, in the order they hear of it: element by element of the containers they were in.
    private func inOrder(_ states: [LifecycleState]) -> [LifecycleState] {
        guard states.count > 1 else { return states }
        let places = states.map(\.marker.identity.disappearPlace)
        var starts: [ObjectIdentifier: Int] = [:]
        for (state, place) in zip(states, places) {
            guard let element = place.element.map(ObjectIdentifier.init) else { continue }
            starts[element] = min(starts[element] ?? .max, state.position)
        }
        let entries = zip(states, places).map { state, place in
            let start = place.element.flatMap { starts[ObjectIdentifier($0)] }
            return (state: state, place: place, start: start ?? -1)
        }
        let sorted = entries.sorted { one, two in
            if one.start != two.start { return one.start < two.start }
            return one.place.isBeforeForDisappear(two.place)
        }
        return sorted.map(\.state)
    }

    /// Works out what happened to the views since the last time: that they appeared or went away, or that a value
    /// changed. It is told in `runLifecycleEvents()`.
    func noteLifecycle() {
        flushRemovalGroups()
        let markers = (readRootOutput(for: DisplayListOutputKey.self)?.items ?? []).compactMap { item in
            if case let .lifecycle(marker)? = item.content { return marker }
            return nil
        }
        var present = Set<ObjectIdentifier>()
        var events: [LifecycleEvent] = []

        for (position, marker) in markers.enumerated() {
            marker.refresh()
            let key = ObjectIdentifier(marker.identity)
            present.insert(key)
            // One that comes back before it is gone from the screen never left.
            let known = lifecycle[key] ?? leaving.removeValue(forKey: key)
            var state = known ?? LifecycleState(marker: marker)
            state.marker = marker
            state.position = position
            switch marker.event {
            case .appear(let action):
                if known == nil { events.append(LifecycleEvent(appearing: marker.identity, action: action)) }
            case .disappear:
                break
            case let .change(value, initial, isSame, action):
                let previous = state.value ?? marker.identity.lastValue
                if let old = previous, !isSame(old) {
                    events.append(LifecycleEvent(isLate: false, place: marker.identity.changePlace) { action(old, value) })
                }
                let isThere = marker.identity.isThere
                if initial, isThere, !state.hasAppeared {
                    events.append(LifecycleEvent(appearing: marker.identity) { action(value, value) })
                }
                state.hasAppeared = isThere
                state.value = value
                marker.identity.lastValue = value
            case let .task(id, isSame, priority, action):
                if state.value.map(isSame) != true {
                    state.task?.cancel()
                    state.task = Task(priority: priority) { @MainActor in await action.run() }
                }
                state.value = id
            }
            lifecycle[key] = state
        }
        if events.count > 1 { events.sort { $0.place.isBefore($1.place) } }

        let someLeft = present.count < lifecycle.count
        if someLeft || hasDepartures {
            // Those that leave with an animation are told once it is over.
            presentation?.show()
            endDepartures()
        }
        guard someLeft else {
            for isLate in [false, true] {
                let actions = events.filter { $0.isLate == isLate }.map(\.action)
                if !actions.isEmpty { lifecycleEvents.append((actions: actions, disappears: [])) }
            }
            return
        }
        var gone: [LifecycleState] = []
        for (key, state) in lifecycle where !present.contains(key) {
            lifecycle[key] = nil
            if presentation?.isLeaving(key) == true { leaving[key] = state } else { gone.append(state) }
        }
        var first: [LifecycleEvent] = []
        var last: [LifecycleEvent] = []
        for state in inOrder(gone) {
            guard let action = state.end() else { continue }
            let identity = state.marker.identity
            let event = LifecycleEvent(isLate: identity.isElement, place: identity.disappearPlace, action: action)
            if event.place.goesFirst { first.append(event) } else { last.append(event) }
        }
        let before = first + events
        for isLate in [false, true] {
            let actions = before.filter { $0.isLate == isLate }.map(\.action)
            let disappears = last.filter { $0.isLate == isLate }.map(\.action)
            if !actions.isEmpty || !disappears.isEmpty {
                lifecycleEvents.append((actions: actions, disappears: disappears))
            }
        }
    }

    /// Runs what `noteLifecycle()` found out.
    ///
    /// - Returns: Whether there was anything to run.
    @discardableResult
    func runLifecycleEvents() -> Bool {
        guard !lifecycleEvents.isEmpty else { return false }
        let batches = lifecycleEvents
        lifecycleEvents = []
        for batch in batches {
            if !batch.actions.isEmpty {
                Update.begin()
                for action in batch.actions { action() }
                Update.end()
            }
            if !batch.disappears.isEmpty {
                flushSynchronousChangesBeforeDisappear()
                Update.begin()
                for action in batch.disappears { action() }
                Update.end()
            }
        }
        return true
    }

    /// Evaluates active `.onChange` observers dirtied synchronously by an `onAppear` before running deferred
    /// `onDisappear` callbacks, matching SwiftUI's ordering [O: AtomicUI/Probes, `restaurant`].
    private func flushSynchronousChangesBeforeDisappear() {
        guard hasPendingTransactions, isInstantiated, !isInvalidated, !Graph.isUpdating else { return }
        flushTransactions()
        var changes: [LifecycleEvent] = []
        for (key, var state) in lifecycle where state.marker.isChange {
            state.marker.refresh()
            if case let .change(value, _, isSame, action) = state.marker.event {
                let previous = state.value ?? state.marker.identity.lastValue
                if let old = previous, !isSame(old) {
                    changes.append(LifecycleEvent(isLate: false, place: state.marker.identity.changePlace) { action(old, value) })
                }
                state.value = value
                state.marker.identity.lastValue = value
                lifecycle[key] = state
            }
        }
        guard !changes.isEmpty else { return }
        if changes.count > 1 { changes.sort { $0.place.isBefore($1.place) } }
        Update.begin()
        for event in changes { event.action() }
        Update.end()
    }

    /// Tells the views that were on their way out, and no longer are, that they went away.
    @_spi(Host) public func finishDepartures() {
        endDepartures()
        guard !leaving.isEmpty else { return }
        let gone = leaving.filter { presentation?.isLeaving($0.key) != true }
        guard !gone.isEmpty else { return }
        for key in gone.keys { leaving[key] = nil }
        let actions = inOrder(Array(gone.values)).compactMap { $0.end() }
        if !actions.isEmpty { lifecycleEvents.append((actions: actions, disappears: [])) }
        runLifecycleEvents()
    }

    /// Tells the views in the drawing what happened to them since the last call: that they appeared or went away, that
    /// a value changed, and starts and cancels their tasks. Call it after rendering.
    ///
    /// - Returns: Whether an action ran, so that it has to be rendered again.
    @discardableResult
    @_spi(Host) public func processLifecycle() -> Bool {
        // A view that appears inside a geometry reader does so with its real size.
        if hasNewReaders {
            hasNewReaders = false
            return true
        }
        // What these actions ask for waits for what they change to be drawn.
        let waiting = actionsAfterDrawing
        actionsAfterDrawing = []
        noteLifecycle()
        let ran = runLifecycleEvents()
        guard !waiting.isEmpty else { return ran }
        Update.begin()
        for action in waiting { action() }
        Update.end()
        return true
    }
}
