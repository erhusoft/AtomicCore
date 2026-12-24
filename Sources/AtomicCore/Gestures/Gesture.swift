/// The declaration of a gesture that recognizes sequences of pointer events.
@MainActor @preconcurrency public protocol Gesture<Value> {
    /// The type representing the gesture's current or final value.
    associatedtype Value

    /// The type of gesture representing the body of `Self`.
    associatedtype Body: Gesture

    /// The content and behavior of the gesture.
    var body: Self.Body { get }

    /// The value of a gesture made of others is that of its body. Its `Value` is inferred from here.
    static func _value(ofBody value: Body.Value) -> Value
}

extension Never: Gesture {
    public typealias Value = Never

    public static func _value(ofBody value: Never) -> Never {}
}

nonisolated extension Gesture where Value == Body.Value {
    public static func _value(ofBody value: Body.Value) -> Value { value }
}

nonisolated extension Gesture where Body == Never {
    /// Never-conforming default body implementation.
    public var body: Never {
        fatalError("Gesture with Never Body cannot evaluate body directly")
    }

    public static func _value(ofBody value: Never) -> Value {}
}

nonisolated extension Gesture {
    /// Combines two gestures to recognize simultaneously.
    public func simultaneously<Other: Gesture>(with other: Other) -> SimultaneousGesture<Self, Other> {
        SimultaneousGesture(self, other)
    }

    /// Combines two gestures exclusively, giving priority to `self`.
    public func exclusively<Other: Gesture>(before other: Other) -> ExclusiveGesture<Self, Other> {
        ExclusiveGesture(self, other)
    }

    /// Returns a gesture that maps the value of this gesture using a closure.
    public func map<T>(_ transform: @escaping (Self.Value) -> T) -> _MapGesture<Self, T> {
        _MapGesture(self, transform: transform)
    }

    /// Adds an action to perform when the gesture's value changes.
    public func onChanged(_ action: @escaping (Self.Value) -> Void) -> _ChangedGesture<Self> where Self.Value: Equatable {
        _ChangedGesture(self, action: action)
    }

    /// Adds an action to perform when the gesture ends.
    public func onEnded(_ action: @escaping (Self.Value) -> Void) -> _EndedGesture<Self> {
        _EndedGesture(self, action: action)
    }
}

/// A gesture that combines two gestures, recognizing both simultaneously.
public struct SimultaneousGesture<First: Gesture, Second: Gesture>: _RemoveGlobalActorIsolation, Gesture {
    /// What each gesture gave, for those that have been recognized (`SwiftUI.SimultaneousGesture.Value`).
    public struct Value {
        public var first: First.Value?
        public var second: Second.Value?

        public init(first: First.Value?, second: Second.Value?) {
            self.first = first
            self.second = second
        }
    }
    public typealias Body = Never

    public var first: First
    public var second: Second

    public init(_ first: First, _ second: Second) {
        self.first = first
        self.second = second
    }
}

/// A gesture that combines two gestures exclusively, giving priority to the first gesture.
public struct ExclusiveGesture<First: Gesture, Second: Gesture>: _RemoveGlobalActorIsolation, Gesture {
    public enum Value {
        case first(First.Value)
        case second(Second.Value)
    }
    public typealias Body = Never

    public var first: First
    public var second: Second

    public init(_ first: First, _ second: Second) {
        self.first = first
        self.second = second
    }
}

/// A gesture that maps its value to a different type.
extension SimultaneousGesture.Value: Equatable where First.Value: Equatable, Second.Value: Equatable {}
extension SimultaneousGesture.Value: Hashable where First.Value: Hashable, Second.Value: Hashable {}
extension ExclusiveGesture.Value: Equatable where First.Value: Equatable, Second.Value: Equatable {}
extension ExclusiveGesture.Value: Hashable where First.Value: Hashable, Second.Value: Hashable {}

public struct _MapGesture<Wrapped: Gesture, Value>: _RemoveGlobalActorIsolation, Gesture {
    public typealias Body = Never

    public var gesture: Wrapped
    public var transform: (Wrapped.Value) -> Value

    public init(_ gesture: Wrapped, transform: @escaping (Wrapped.Value) -> Value) {
        self.gesture = gesture
        self.transform = transform
    }

    public static func _value(ofBody value: Never) -> Value {}
}

/// A gesture that invokes a closure when its value changes.
public struct _ChangedGesture<Wrapped: Gesture>: _RemoveGlobalActorIsolation, Gesture where Wrapped.Value: Equatable {
    public typealias Value = Wrapped.Value
    public typealias Body = Never

    public var gesture: Wrapped
    public var action: (Wrapped.Value) -> Void

    public init(_ gesture: Wrapped, action: @escaping (Wrapped.Value) -> Void) {
        self.gesture = gesture
        self.action = action
    }
}

/// A gesture that invokes a closure when the gesture ends.
public struct _EndedGesture<Wrapped: Gesture>: _RemoveGlobalActorIsolation, Gesture {
    public typealias Value = Wrapped.Value
    public typealias Body = Never

    public var gesture: Wrapped
    public var action: (Wrapped.Value) -> Void

    public init(_ gesture: Wrapped, action: @escaping (Wrapped.Value) -> Void) {
        self.gesture = gesture
        self.action = action
    }
}

/// A gesture that recognizes one or more taps.
public struct TapGesture: _RemoveGlobalActorIsolation, Gesture {
    public typealias Value = ()
    public typealias Body = Never

    /// The required number of taps.
    public var count: Int

    /// Creates a tap gesture with the given tap count.
    public init(count: Int = 1) {
        self.count = count
    }
}

/// A type-erased gesture.
public struct AnyGesture<Value>: _RemoveGlobalActorIsolation, Gesture {
    public typealias Body = Never

    let makeRecognition: (Bool) -> _GestureRecognition<Value>?
    let taps: (_ ending: @escaping (Value) -> Void) -> [_TapAlternative]?
    let longPress: _LongPressSettings?

    public init<G: Gesture>(_ gesture: G) where G.Value == Value {
        self.makeRecognition = { gestureRecognition(for: gesture, includeLegacy: $0) }
        self.taps = { ending in tapAlternatives(of: gesture, ending: ending) }
        self.longPress = (gesture as? _LongPressProviding)?._longPress
    }

    public static func _value(ofBody value: Never) -> Value {}
}
