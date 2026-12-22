import AtomicGraph

/// What the host remembers about a view that asked to hear about its life.
struct LifecycleState {
    var marker: LifecycleMarker
    /// The value or task id last seen.
    var value: Any?
    var task: Task<Void, Never>?
}

extension GraphHost {
    /// Tells every view that it went away, and cancels the tasks, as when the root view leaves its window or is let go.
    /// Drawing them again makes them appear again.
    @_spi(Host) public func endLifecycle() {
        guard !lifecycle.isEmpty else { return }
        let ended = lifecycle.values
        lifecycle = [:]
        Update.begin()
        for state in ended {
            state.task?.cancel()
            if case .disappear(let action) = state.marker.event { action() }
        }
        Update.end()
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
        let markers = (readRootOutput(for: DisplayListOutputKey.self)?.items ?? []).compactMap { item in
            if case let .lifecycle(marker)? = item.content { return marker }
            return nil
        }
        var present = Set<ObjectIdentifier>()
        var actions: [() -> Void] = []
        var gone = lifecycle

        for marker in markers {
            let key = ObjectIdentifier(marker.identity)
            present.insert(key)
            let known = lifecycle[key]
            var state = known ?? LifecycleState(marker: marker)
            state.marker = marker
            switch marker.event {
            case .appear(let action):
                if known == nil { actions.append(action) }
            case .disappear:
                break
            case let .change(value, initial, isSame, action):
                if let old = state.value {
                    if !isSame(old) { actions.append { action(old, value) } }
                } else if initial {
                    actions.append { action(value, value) }
                }
                state.value = value
            case let .task(id, isSame, priority, action):
                if state.value.map(isSame) != true {
                    state.task?.cancel()
                    state.task = Task(priority: priority) { @MainActor in await action.run() }
                }
                state.value = id
            }
            lifecycle[key] = state
        }

        for (key, state) in gone where !present.contains(key) {
            state.task?.cancel()
            if case .disappear(let action) = state.marker.event { actions.insert(action, at: 0) }
            lifecycle[key] = nil
        }
        gone = [:]

        guard !actions.isEmpty || !waiting.isEmpty else { return false }
        Update.begin()
        for action in actions { action() }
        for action in waiting { action() }
        Update.end()
        return true
    }
}
