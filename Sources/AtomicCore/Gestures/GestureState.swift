/// A value that a gesture sets while it is under way, and that goes back to what it was when the gesture ends
/// (`SwiftUI.GestureState`).
@propertyWrapper
public struct GestureState<Value>: DynamicProperty {
    private let state: State<Value>
    private let initial: Value
    private let onReset: (Value, inout Transaction) -> Void

    public init(wrappedValue: Value) { self.init(wrappedValue: wrappedValue, reset: { _, _ in }) }

    public init(initialValue: Value) { self.init(wrappedValue: initialValue) }

    /// Goes back with `resetTransaction`, which may animate it.
    public init(wrappedValue: Value, resetTransaction: Transaction) {
        self.init(wrappedValue: wrappedValue, reset: { _, transaction in transaction = resetTransaction })
    }

    public init(initialValue: Value, resetTransaction: Transaction) {
        self.init(wrappedValue: initialValue, resetTransaction: resetTransaction)
    }

    /// Goes back with the transaction that `reset` changes, given the last value.
    public init(wrappedValue: Value, reset: @escaping (Value, inout Transaction) -> Void) {
        state = State(wrappedValue: wrappedValue)
        initial = wrappedValue
        onReset = reset
    }

    public init(initialValue: Value, reset: @escaping (Value, inout Transaction) -> Void) {
        self.init(wrappedValue: initialValue, reset: reset)
    }

    public var wrappedValue: Value { state.wrappedValue }

    /// What `updating(_:body:)` takes.
    public var projectedValue: GestureState<Value> { self }

    func update(_ change: (inout Value, inout Transaction) -> Void) {
        var value = state.wrappedValue, transaction = Transaction()
        change(&value, &transaction)
        withTransaction(transaction) { state.wrappedValue = value }
    }

    func reset() {
        var transaction = Transaction()
        onReset(state.wrappedValue, &transaction)
        withTransaction(transaction) { state.wrappedValue = initial }
    }
}

extension GestureState where Value: ExpressibleByNilLiteral {
    public init(resetTransaction: Transaction = Transaction()) {
        self.init(wrappedValue: nil, resetTransaction: resetTransaction)
    }

    public init(reset: @escaping (Value, inout Transaction) -> Void) { self.init(wrappedValue: nil, reset: reset) }
}

/// A gesture that sets some state while it is under way (`SwiftUI.GestureStateGesture`).
public struct GestureStateGesture<Base: Gesture, State>: _RemoveGlobalActorIsolation, Gesture {
    public typealias Value = Base.Value
    public typealias Body = Never

    public var base: Base
    public var state: GestureState<State>
    public var body: (Value, inout State, inout Transaction) -> Void

    public init(base: Base, state: GestureState<State>, body: @escaping (Value, inout State, inout Transaction) -> Void) {
        self.base = base
        self.state = state
        self.body = body
    }
}

extension GestureStateGesture: GestureRecognitionWrapper {
    func recognition(includeLegacy: Bool) -> _GestureRecognition<Value>? {
        guard let source = gestureRecognition(for: base) else { return nil }
        return _GestureRecognition(inputs: source.inputs) {
            let machine = source.make()
            var isSet = false
            return GestureMachine { input in
                var update = machine.step(input)
                if machine.status.isTerminal {
                    guard isSet else { return update }
                    isSet = false
                    update = update ?? GestureUpdate(status: .failed)
                    update?.actions.append { state.reset() }
                } else if let value = update?.status.changedValue {
                    isSet = true
                    update?.actions.append { state.update { body(value, &$0, &$1) } }
                }
                return update
            }
        }
    }
}

nonisolated extension Gesture {
    /// Sets `state` with `body` each time this gesture changes, and puts it back when it ends
    /// (`SwiftUI.Gesture.updating(_:body:)`).
    public func updating<State>(
        _ state: GestureState<State>, body: @escaping (Value, inout State, inout Transaction) -> Void
    ) -> GestureStateGesture<Self, State> {
        GestureStateGesture(base: self, state: state, body: body)
    }
}
