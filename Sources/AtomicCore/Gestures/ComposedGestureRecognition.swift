/// Wrappers can preserve the native fast path for a stand-alone tap or press, while still
/// exposing a recognizer for that same gesture when it is nested in a composition.
protocol GestureRecognitionWrapper<Value>: _RemoveGlobalActorIsolation, Gesture {
    func recognition(includeLegacy: Bool) -> _GestureRecognition<Value>?
}

extension _ChangedGesture: GestureRecognitionWrapper {
    func recognition(includeLegacy: Bool) -> _GestureRecognition<Value>? {
        guard let source = gestureRecognition(for: gesture, includeLegacy: includeLegacy) else { return nil }
        return _GestureRecognition(inputs: source.inputs) {
            let machine = source.make()
            var previous: Value?
            return GestureMachine { input in
                guard var update = machine.step(input) else { return nil }
                if let value = update.status.changedValue, previous != value {
                    previous = value
                    update.actions.append { action(value) }
                }
                return update
            }
        }
    }
}

extension _EndedGesture: GestureRecognitionWrapper {
    func recognition(includeLegacy: Bool) -> _GestureRecognition<Value>? {
        guard let source = gestureRecognition(for: gesture, includeLegacy: includeLegacy) else { return nil }
        return _GestureRecognition(inputs: source.inputs) {
            let machine = source.make()
            return GestureMachine { input in
                guard var update = machine.step(input) else { return nil }
                if case let .ended(value, _) = update.status {
                    update.actions.append { action(value) }
                }
                return update
            }
        }
    }
}

extension _MapGesture: GestureRecognitionWrapper {
    func recognition(includeLegacy: Bool) -> _GestureRecognition<Value>? {
        guard let source = gestureRecognition(for: gesture, includeLegacy: includeLegacy) else { return nil }
        return _GestureRecognition(inputs: source.inputs) {
            let machine = source.make()
            return GestureMachine { machine.step($0)?.map(transform) }
        }
    }
}

extension AnyGesture: GestureRecognitionWrapper {
    func recognition(includeLegacy: Bool) -> _GestureRecognition<Value>? {
        makeRecognition(includeLegacy)
    }
}

extension SimultaneousGesture: _GestureRecognitionProviding {
    public var _gestureRecognition: _GestureRecognition<Value>? {
        guard let first = gestureRecognition(for: first), let second = gestureRecognition(for: second) else { return nil }
        return _GestureRecognition(inputs: first.inputs.union(second.inputs)) {
            let a = first.make()
            let b = second.make()
            return GestureMachine { input in
                let left = a.step(input)
                let right = b.step(input)
                if input.endsInput {
                    a.failIfIdle()
                    b.failIfIdle()
                }
                let actions = (left?.actions ?? []) + (right?.actions ?? [])
                let value = Value(first: a.status.currentValue, second: b.status.currentValue)
                let changed = left?.status.changedValue != nil || right?.status.changedValue != nil
                if a.status.isTerminal && b.status.isTerminal {
                    if case .cancel = input { return GestureUpdate(status: .failed, actions: actions) }
                    let status: GestureStatus<Value> = a.status.value == nil && b.status.value == nil
                        ? .failed : .ended(value, changed: changed)
                    return GestureUpdate(status: status, actions: actions)
                }
                guard left != nil || right != nil else { return nil }
                let status: GestureStatus<Value> = a.status.value != nil || b.status.value != nil
                    ? .active(value, changed: changed)
                    : .waiting(value: value.first != nil || value.second != nil ? value : nil)
                return GestureUpdate(status: status, actions: actions, deadline: earliest(a.deadline, b.deadline))
            }
        }
    }
}

extension ExclusiveGesture: _GestureRecognitionProviding {
    public var _gestureRecognition: _GestureRecognition<Value>? {
        guard let first = gestureRecognition(for: first), let second = gestureRecognition(for: second) else { return nil }
        return _GestureRecognition(inputs: first.inputs.union(second.inputs)) {
            let a = first.make()
            let b = second.make()
            var winner: Bool?
            var deferred: [() -> Void] = []
            return GestureMachine { input in
                if winner == true { return a.step(input)?.map(Value.first) }
                if winner == false { return b.step(input)?.map(Value.second) }
                let left = a.step(input)
                if a.status.value != nil {
                    winner = true
                    deferred.removeAll()
                    return left?.map(Value.first)
                }
                let right = b.step(input)
                if case .cancel = input {
                    deferred.removeAll()
                    return GestureUpdate(status: .failed, actions: left?.actions ?? [])
                }
                if input.endsInput {
                    a.failIfIdle()
                    b.failIfIdle()
                }
                var actions = left?.actions ?? []
                deferred += right?.actions ?? []
                if a.status.isTerminal {
                    winner = false
                    actions += deferred
                    deferred.removeAll()
                    let status: GestureStatus<Value>
                    if case let .ended(value, _) = b.status, right == nil {
                        // The fallback recognized earlier and has never delivered its value.
                        status = .ended(.second(value), changed: true)
                    } else {
                        status = b.status.map(Value.second)
                    }
                    return GestureUpdate(status: status, actions: actions, deadline: b.deadline)
                }
                return GestureUpdate(status: .waiting(deadline: earliest(a.deadline, b.deadline)),
                                     actions: actions)
            }
        }
    }
}

func earliest(_ a: Double?, _ b: Double?) -> Double? {
    if let a, let b { return min(a, b) }
    return a ?? b
}
