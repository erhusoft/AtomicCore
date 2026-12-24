/// A gesture that waits for another one to end before it begins (`SwiftUI.SequenceGesture`).
public struct SequenceGesture<First: Gesture, Second: Gesture>: _RemoveGlobalActorIsolation, Gesture {
    public enum Value {
        /// The first one is under way.
        case first(First.Value)
        /// The first one ended, and the second has a value once it is recognized.
        case second(First.Value, Second.Value?)
    }
    public typealias Body = Never

    public var first: First
    public var second: Second

    public init(_ first: First, _ second: Second) {
        self.first = first
        self.second = second
    }
}

extension SequenceGesture.Value: Equatable where First.Value: Equatable, Second.Value: Equatable {}
extension SequenceGesture.Value: Sendable where First.Value: Sendable, Second.Value: Sendable {}

extension SequenceGesture: _GestureRecognitionProviding {
    public var _gestureRecognition: _GestureRecognition<Value>? {
        guard let first = gestureRecognition(for: first), let second = gestureRecognition(for: second) else { return nil }
        return _GestureRecognition(inputs: first.inputs.union(second.inputs)) {
            let a = first.make(), b = second.make()
            var firstValue: First.Value?
            /// The pointer, while it is down.
            var pointer: GesturePointerEvent?

            func following(_ value: First.Value, _ actions: [() -> Void]) -> GestureUpdate<Value> {
                let status: GestureStatus<Value> = switch b.status {
                // With the pointer up, it waits for it to go down again.
                case let .waiting(_, inside): .waiting(deadline: b.deadline ?? .infinity, value: .second(value, inside))
                default: b.status.map { .second(value, $0) }
                }
                return GestureUpdate(status: status, actions: actions, deadline: b.deadline)
            }
            return GestureMachine { input in
                if case let .pointer(event) = input {
                    pointer = event.phase == .ended || event.phase == .cancelled ? nil : event
                }
                if let value = firstValue {
                    // The pointer went down somewhere else.
                    if case .clock(.infinity) = input { return GestureUpdate(status: .failed) }
                    if case .cancel = input {
                        return GestureUpdate(status: .failed, actions: b.step(input)?.actions ?? [])
                    }
                    return b.step(input).map { following(value, $0.actions) }
                }
                let update = a.step(input)
                guard case let .ended(value, _) = a.status else {
                    return update.map {
                        GestureUpdate(status: a.status.isTerminal ? .failed
                                        : .waiting(deadline: a.deadline, value: a.status.currentValue.map(Value.first)),
                                      actions: $0.actions, deadline: $0.deadline)
                    }
                }
                firstValue = value
                // The second one begins with the pointer that is still down.
                let begun = pointer.flatMap { b.step(.pointer($0.beginning)) }
                return following(value, (update?.actions ?? []) + (begun?.actions ?? []))
            }
        }
    }
}

private extension GesturePointerEvent {
    var beginning: GesturePointerEvent {
        GesturePointerEvent(phase: .began, point: point, start: start, time: time, id: id, inside: inside, convert: convert)
    }
}

/// A gesture that is recognized only while some keys are held (`SwiftUI._ModifiersGesture`).
public struct _ModifiersGesture<Base: Gesture>: _RemoveGlobalActorIsolation, Gesture {
    public typealias Value = Base.Value
    public typealias Body = Never

    public var base: Base
    public var modifiers: EventModifiers
}

enum HeldKeys { nonisolated(unsafe) static var current: () -> EventModifiers = { [] } }

/// Tells gestures how to know which keys are held.
@_spi(Host) public func _setHeldModifiers(_ held: @escaping () -> EventModifiers) { HeldKeys.current = held }

extension _ModifiersGesture: GestureRecognitionWrapper {
    func recognition(includeLegacy: Bool) -> _GestureRecognition<Value>? {
        guard let source = gestureRecognition(for: base) else { return nil }
        var inputs = source.inputs
        inputs.modifiers.formUnion(modifiers)
        return _GestureRecognition(inputs: inputs) {
            let machine = source.make()
            return GestureMachine { input in
                if !machine.started, !HeldKeys.current().isSuperset(of: modifiers) { return GestureUpdate(status: .failed) }
                return machine.step(input)
            }
        }
    }
}

nonisolated extension Gesture {
    /// Begins `other` once this gesture ends (`SwiftUI.Gesture.sequenced(before:)`).
    public func sequenced<Other: Gesture>(before other: Other) -> SequenceGesture<Self, Other> { SequenceGesture(self, other) }

    /// Recognizes this gesture only while `modifiers` are held (`SwiftUI.Gesture.modifiers(_:)`).
    public func modifiers(_ modifiers: EventModifiers) -> _ModifiersGesture<Self> {
        _ModifiersGesture(base: self, modifiers: modifiers)
    }
}
