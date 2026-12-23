/// An optional value kept apart, for what is seldom there and is large: copying what holds it copies a reference.
@propertyWrapper struct Boxed<Value: Sendable>: Sendable {
    private final class Storage: Sendable {
        let value: Value

        init(_ value: Value) { self.value = value }
    }

    private var storage: Storage?

    init() {}
    init(wrappedValue: Value?) { storage = wrappedValue.map(Storage.init) }

    var wrappedValue: Value? {
        get { storage?.value }
        set { storage = newValue.map(Storage.init) }
    }
}

extension Boxed: Equatable where Value: Equatable {
    static func == (lhs: Boxed, rhs: Boxed) -> Bool {
        lhs.storage === rhs.storage || lhs.wrappedValue == rhs.wrappedValue
    }
}
