#if !canImport(Combine)
import Foundation

/// Whoever listens to a subject, in the order they came.
final class Listeners<Output, Failure: Error>: @unchecked Sendable {
    private let lock = NSRecursiveLock()
    private var next = 0
    private var all: [(id: Int, value: (Output) -> Void, completion: (Subscribers.Completion<Failure>) -> Void)] = []
    private var end: Subscribers.Completion<Failure>?

    func add<S: Subscriber>(_ subscriber: S, first: () -> Output? = { nil }) where S.Input == Output, S.Failure == Failure {
        lock.lock()
        let end = end
        let id = next
        next += 1
        if end == nil {
            all.append((id, { _ = subscriber.receive($0) }, { subscriber.receive(completion: $0) }))
        }
        lock.unlock()
        subscriber.receive(subscription: ClosureSubscription { [weak self] in self?.remove(id) })
        if let end { return subscriber.receive(completion: end) }
        if let value = first() { _ = subscriber.receive(value) }
    }

    private func remove(_ id: Int) {
        lock.lock()
        defer { lock.unlock() }
        all.removeAll { $0.id == id }
    }

    private func contains(_ id: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return all.contains { $0.id == id }
    }

    func send(_ value: Output) {
        lock.lock()
        let now = all
        lock.unlock()
        // One may stop listening because of what another did with the value.
        for listener in now where contains(listener.id) { listener.value(value) }
    }

    func send(completion: Subscribers.Completion<Failure>) {
        lock.lock()
        let now = end == nil ? all : []
        if end == nil { end = completion }
        all = []
        lock.unlock()
        now.forEach { $0.completion(completion) }
    }
}

public protocol Subject<Output, Failure>: AnyObject, Publisher {
    func send(_ value: Output)
    func send(completion: Subscribers.Completion<Failure>)
}

extension Subject where Output == Void {
    public func send() { send(()) }
}

public final class PassthroughSubject<Output, Failure: Error>: Subject {
    private let listeners = Listeners<Output, Failure>()
    public init() {}
    public func send(_ value: Output) { listeners.send(value) }
    public func send(completion: Subscribers.Completion<Failure>) { listeners.send(completion: completion) }
    public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure { listeners.add(subscriber) }
}

public final class CurrentValueSubject<Output, Failure: Error>: Subject {
    private let listeners = Listeners<Output, Failure>()
    private var current: Output

    public init(_ value: Output) { current = value }

    public var value: Output {
        get { current }
        set { send(newValue) }
    }

    public func send(_ value: Output) {
        current = value
        listeners.send(value)
    }
    public func send(completion: Subscribers.Completion<Failure>) { listeners.send(completion: completion) }
    public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
        listeners.add(subscriber) { self.current }
    }
}
#endif
