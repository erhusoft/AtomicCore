import AtomicGraph

/// Writes to another binding in a transaction of its own.
private final class TransactionLocation<Value>: BindingLocation<Value> {
    private let base: Binding<Value>
    private let transaction: Transaction

    init(_ base: Binding<Value>, _ transaction: Transaction) {
        self.base = base
        self.transaction = transaction
    }

    override func get() -> Value { base.wrappedValue }
    override func set(_ value: Value) {
        // The change of an animation around this one keeps its own.
        var current = _currentTransaction
        if current.animation == nil, !current.disablesAnimations {
            current.animation = transaction.animation
            current.disablesAnimations = transaction.disablesAnimations
        }
        withTransaction(current) { base.wrappedValue = value }
    }
    override var comparedContent: Any? { (base, transaction) }
}

/// The value of another binding, as an optional or without being one.
private final class ConvertedLocation<Base, Value>: BindingLocation<Value> {
    private let base: Binding<Base>
    private let read: (Base) -> Value
    private let write: (Value) -> Base?

    init(_ base: Binding<Base>, read: @escaping (Base) -> Value, write: @escaping (Value) -> Base?) {
        self.base = base
        self.read = read
        self.write = write
    }

    override func get() -> Value { read(base.wrappedValue) }
    override func set(_ value: Value) {
        guard let value = write(value) else { return }
        base.wrappedValue = value
    }
    override var comparedContent: Any? { base }
}

/// Reads what an optional binding had when it no longer has a value: a view about to go still reads it.
private final class UnwrappedLocation<Value>: BindingLocation<Value> {
    private let base: Binding<Value?>
    private var last: Value

    init(_ base: Binding<Value?>, _ value: Value) {
        self.base = base
        last = value
    }

    override func get() -> Value {
        if let value = base.wrappedValue { last = value }
        return last
    }
    override func set(_ value: Value) { if base.wrappedValue != nil { base.wrappedValue = value } }
    override var comparedContent: Any? { base }
}

extension Binding {
    /// The same binding (`SwiftUI.Binding.init(projectedValue:)`).
    public init(projectedValue: Binding<Value>) { self = projectedValue }

    /// A binding to an optional from one to a value that always is; writing `nil` does nothing
    /// (`SwiftUI.Binding.init(_:)`).
    public init<V>(_ base: Binding<V>) where Value == V? {
        self.init(ConvertedLocation(base, read: { $0 }, write: { $0 }))
    }

    /// A binding to the value of an optional, or `nil` when it has none.
    public init?(_ base: Binding<Value?>) {
        guard let value = base.wrappedValue else { return nil }
        self.init(UnwrappedLocation(base, value))
    }

    /// A binding to the value under a type that hides its own.
    public init<V: Hashable>(_ base: Binding<V>) where Value == AnyHashable {
        self.init(ConvertedLocation(base, read: { AnyHashable($0) }, write: { $0.base as? V }))
    }

    /// A binding whose changes are made in `transaction` (`SwiftUI.Binding.transaction(_:)`).
    public func transaction(_ transaction: Transaction) -> Binding<Value> {
        Binding(TransactionLocation(self, transaction))
    }

    /// A binding whose changes are animated (`SwiftUI.Binding.animation(_:)`).
    public func animation(_ animation: Animation? = .default) -> Binding<Value> {
        var transaction = Transaction()
        transaction.animation = animation
        return self.transaction(transaction)
    }
}

extension Binding: DynamicProperty {}

extension Binding: Identifiable where Value: Identifiable {
    public var id: Value.ID { wrappedValue.id }
}

extension Binding: Sequence where Value: MutableCollection {
    public typealias Element = Binding<Value.Element>
    public typealias Iterator = IndexingIterator<Binding<Value>>
    public typealias SubSequence = Slice<Binding<Value>>
}

extension Binding: Collection where Value: MutableCollection {
    public typealias Index = Value.Index
    public typealias Indices = Value.Indices

    public var startIndex: Value.Index { wrappedValue.startIndex }
    public var endIndex: Value.Index { wrappedValue.endIndex }
    public var indices: Value.Indices { wrappedValue.indices }
    public func index(after i: Value.Index) -> Value.Index { wrappedValue.index(after: i) }
    public func formIndex(after i: inout Value.Index) { wrappedValue.formIndex(after: &i) }
}

extension Binding: BidirectionalCollection where Value: BidirectionalCollection, Value: MutableCollection {
    public func index(before i: Value.Index) -> Value.Index { wrappedValue.index(before: i) }
    public func formIndex(before i: inout Value.Index) { wrappedValue.formIndex(before: &i) }
}

extension Binding: RandomAccessCollection where Value: MutableCollection, Value: RandomAccessCollection {}

extension Alignment {
    public static let centerFirstTextBaseline = Alignment(horizontal: .center, vertical: .firstTextBaseline)
    public static let centerLastTextBaseline = Alignment(horizontal: .center, vertical: .lastTextBaseline)
    public static let leadingFirstTextBaseline = Alignment(horizontal: .leading, vertical: .firstTextBaseline)
    public static let leadingLastTextBaseline = Alignment(horizontal: .leading, vertical: .lastTextBaseline)
    public static let trailingFirstTextBaseline = Alignment(horizontal: .trailing, vertical: .firstTextBaseline)
    public static let trailingLastTextBaseline = Alignment(horizontal: .trailing, vertical: .lastTextBaseline)
}
