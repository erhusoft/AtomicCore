#if !canImport(Combine)
// The part of Combine that AtomicCore, AtomicUI and their apps use, for the systems that do not have it. On macOS the
// module only reexports the Combine of the system.
import Dispatch

public enum Subscribers {
    public enum Completion<Failure: Error> {
        case finished
        case failure(Failure)
    }

    /// How many values a subscriber wants. The publishers here send all that they have.
    public struct Demand: Equatable, Hashable, Sendable {
        let count: Int?
        public static let unlimited = Demand(count: nil)
        public static let none = Demand(count: 0)
        public static func max(_ value: Int) -> Demand { Demand(count: value) }
    }
}

extension Subscribers.Completion: Equatable where Failure: Equatable {}
extension Subscribers.Completion: Sendable {}

public protocol Cancellable {
    func cancel()
}

public protocol Subscription: Cancellable, AnyObject {
    func request(_ demand: Subscribers.Demand)
}

public protocol Subscriber<Input, Failure> {
    associatedtype Input
    associatedtype Failure: Error
    func receive(subscription: any Subscription)
    func receive(_ input: Input) -> Subscribers.Demand
    func receive(completion: Subscribers.Completion<Failure>)
}

public protocol Publisher<Output, Failure> {
    associatedtype Output
    associatedtype Failure: Error
    func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure
}

/// Cancels when it goes away.
public final class AnyCancellable: Cancellable, Hashable {
    private var action: (() -> Void)?

    public init(_ cancel: @escaping () -> Void) { action = cancel }
    public init<C: Cancellable>(_ canceller: C) { action = { canceller.cancel() } }
    deinit { cancel() }

    public func cancel() {
        let action = action
        self.action = nil
        action?()
    }

    public func store(in set: inout Set<AnyCancellable>) { set.insert(self) }
    public func store<C: RangeReplaceableCollection>(in collection: inout C) where C.Element == AnyCancellable {
        collection.append(self)
    }

    public static func == (a: AnyCancellable, b: AnyCancellable) -> Bool { a === b }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

/// A subscriber made of closures.
final class Sink<Input, Failure: Error>: Subscriber, Cancellable {
    private var subscription: (any Subscription)?
    private var onValue: ((Input) -> Void)?
    private var onCompletion: ((Subscribers.Completion<Failure>) -> Void)?
    private var isCancelled = false

    init(completion: @escaping (Subscribers.Completion<Failure>) -> Void, value: @escaping (Input) -> Void) {
        onCompletion = completion
        onValue = value
    }

    func receive(subscription: any Subscription) {
        guard !isCancelled else { return subscription.cancel() }
        self.subscription = subscription
        subscription.request(.unlimited)
    }

    func receive(_ input: Input) -> Subscribers.Demand {
        onValue?(input)
        return .none
    }

    func receive(completion: Subscribers.Completion<Failure>) {
        let action = onCompletion
        forget()
        action?(completion)
    }

    func cancel() {
        isCancelled = true
        let subscription = subscription
        forget()
        subscription?.cancel()
    }

    private func forget() {
        onValue = nil
        onCompletion = nil
        subscription = nil
    }
}

/// Takes a value to another queue, where it is used alone.
private struct Unchecked<Value>: @unchecked Sendable {
    let value: Value
    init(_ value: Value) { self.value = value }
}

/// A subscription that only knows how to stop.
final class ClosureSubscription: Subscription {
    private var action: (() -> Void)?
    init(_ cancel: @escaping () -> Void = {}) { action = cancel }
    func request(_ demand: Subscribers.Demand) {}
    func cancel() {
        let action = action
        self.action = nil
        action?()
    }
}

extension Publisher {
    public func sink(receiveCompletion: @escaping (Subscribers.Completion<Failure>) -> Void,
                     receiveValue: @escaping (Output) -> Void) -> AnyCancellable {
        let sink = Sink(completion: receiveCompletion, value: receiveValue)
        receive(subscriber: sink)
        return AnyCancellable { sink.cancel() }
    }

    public func eraseToAnyPublisher() -> AnyPublisher<Output, Failure> { AnyPublisher(self) }
}

extension Publisher where Failure == Never {
    public func sink(receiveValue: @escaping (Output) -> Void) -> AnyCancellable {
        sink(receiveCompletion: { _ in }, receiveValue: receiveValue)
    }

    public func assign<Root: AnyObject>(to keyPath: ReferenceWritableKeyPath<Root, Output>, on object: Root) -> AnyCancellable {
        sink { object[keyPath: keyPath] = $0 }
    }
}

public struct AnyPublisher<Output, Failure: Error>: Publisher {
    /// Subscribes, and gives how to stop.
    private let subscribe: (@escaping (Output) -> Void, @escaping (Subscribers.Completion<Failure>) -> Void) -> AnyCancellable

    public init<P: Publisher>(_ publisher: P) where P.Output == Output, P.Failure == Failure {
        subscribe = { value, completion in publisher.sink(receiveCompletion: completion, receiveValue: value) }
    }

    init(_ subscribe: @escaping (@escaping (Output) -> Void, @escaping (Subscribers.Completion<Failure>) -> Void)
         -> AnyCancellable) {
        self.subscribe = subscribe
    }

    public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
        let relay = Relay<Output, Failure>()
        subscriber.receive(subscription: relay)
        relay.start(subscribe, to: subscriber)
    }
}

/// Joins what an ``AnyPublisher`` wraps with its subscriber.
private final class Relay<Output, Failure: Error>: Subscription {
    private var upstream: AnyCancellable?
    private var isOver = false

    func start<S: Subscriber>(
        _ subscribe: (@escaping (Output) -> Void, @escaping (Subscribers.Completion<Failure>) -> Void) -> AnyCancellable,
        to subscriber: S
    ) where S.Input == Output, S.Failure == Failure {
        guard !isOver else { return }
        let upstream = subscribe({ [self] in
            if !isOver { _ = subscriber.receive($0) }
        }, { [self] in
            guard !isOver else { return }
            isOver = true
            self.upstream = nil
            subscriber.receive(completion: $0)
        })
        if isOver { upstream.cancel() } else { self.upstream = upstream }
    }

    func request(_ demand: Subscribers.Demand) {}
    func cancel() {
        isOver = true
        let upstream = upstream
        self.upstream = nil
        upstream?.cancel()
    }
}

// MARK: - Operators

extension Publisher {
    public func map<T>(_ transform: @escaping (Output) -> T) -> AnyPublisher<T, Failure> {
        AnyPublisher { value, completion in sink(receiveCompletion: completion) { value(transform($0)) } }
    }

    public func compactMap<T>(_ transform: @escaping (Output) -> T?) -> AnyPublisher<T, Failure> {
        AnyPublisher { value, completion in
            sink(receiveCompletion: completion) { if let new = transform($0) { value(new) } }
        }
    }

    public func filter(_ isIncluded: @escaping (Output) -> Bool) -> AnyPublisher<Output, Failure> {
        AnyPublisher { value, completion in sink(receiveCompletion: completion) { if isIncluded($0) { value($0) } } }
    }

    public func dropFirst(_ count: Int = 1) -> AnyPublisher<Output, Failure> {
        AnyPublisher { value, completion in
            var left = count
            return sink(receiveCompletion: completion) { if left > 0 { left -= 1 } else { value($0) } }
        }
    }

    /// Waits for the end, and sends all the values in one array (`Combine.Publisher.collect()`). A failure is passed on
    /// without the values.
    public func collect() -> AnyPublisher<[Output], Failure> {
        AnyPublisher { value, completion in
            var all: [Output] = []
            return sink(receiveCompletion: { end in
                if case .finished = end { value(all) }
                completion(end)
            }) { all.append($0) }
        }
    }

    public func removeDuplicates() -> AnyPublisher<Output, Failure> where Output: Equatable {
        AnyPublisher { value, completion in
            var last: Output?
            return sink(receiveCompletion: completion) {
                guard last != $0 else { return }
                last = $0
                value($0)
            }
        }
    }
}

extension Publisher {
    /// The values of this publisher and of `other`, as they come (`Combine.Publisher.merge(with:)`). It finishes when both
    /// have finished, and fails with the first failure, stopping the other.
    public func merge<P: Publisher>(with other: P) -> AnyPublisher<Output, Failure>
    where P.Output == Output, P.Failure == Failure {
        merging([eraseToAnyPublisher(), other.eraseToAnyPublisher()])
    }

    /// The values of this publisher and of two more, as they come (`Combine.Publisher.merge(with:_:)`).
    public func merge<B: Publisher, C: Publisher>(with b: B, _ c: C) -> AnyPublisher<Output, Failure>
    where B.Output == Output, B.Failure == Failure, C.Output == Output, C.Failure == Failure {
        merging([eraseToAnyPublisher(), b.eraseToAnyPublisher(), c.eraseToAnyPublisher()])
    }

    /// Sends the values and the end on `queue`, each later and in order (`Combine.Publisher.receive(on:options:)` with a
    /// dispatch queue).
    public func receive(on queue: DispatchQueue) -> AnyPublisher<Output, Failure> {
        AnyPublisher { value, completion in
            // What goes to the queue is used there alone, in order.
            let send = Unchecked((value, completion))
            return sink(receiveCompletion: { end in
                let end = Unchecked(end)
                queue.async { send.value.1(end.value) }
            }) { new in
                let new = Unchecked(new)
                queue.async { send.value.0(new.value) }
            }
        }
    }

    private func merging(_ all: [AnyPublisher<Output, Failure>]) -> AnyPublisher<Output, Failure> {
        AnyPublisher { value, completion in
            var left = all.count
            var isOver = false
            var upstreams: [AnyCancellable] = []
            for publisher in all {
                guard !isOver else { break }
                upstreams.append(publisher.sink(receiveCompletion: { end in
                    guard !isOver else { return }
                    switch end {
                    case .finished:
                        left -= 1
                        guard left == 0 else { return }
                        isOver = true
                        completion(end)
                    case .failure:
                        isOver = true
                        upstreams.forEach { $0.cancel() }
                        completion(end)
                    }
                }) { if !isOver { value($0) } })
            }
            return AnyCancellable { upstreams.forEach { $0.cancel() } }
        }
    }
}

extension Publishers {
    /// Sends the elements of a sequence and finishes (`Combine.Publishers.Sequence`).
    public struct Sequence<Elements: Swift.Sequence, Failure: Error>: Publisher {
        public typealias Output = Elements.Element
        public let sequence: Elements

        public init(sequence: Elements) { self.sequence = sequence }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            var isCancelled = false
            subscriber.receive(subscription: ClosureSubscription { isCancelled = true })
            for element in sequence {
                guard !isCancelled else { return }
                _ = subscriber.receive(element)
            }
            if !isCancelled { subscriber.receive(completion: .finished) }
        }
    }
}

extension Sequence {
    /// A publisher of the elements (`Combine.Sequence.publisher`).
    public var publisher: Publishers.Sequence<Self, Never> { Publishers.Sequence(sequence: self) }
}

/// Sends one value and finishes.
public struct Just<Output>: Publisher {
    public typealias Failure = Never
    public let output: Output
    public init(_ output: Output) { self.output = output }

    public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Never {
        subscriber.receive(subscription: ClosureSubscription())
        _ = subscriber.receive(output)
        subscriber.receive(completion: .finished)
    }
}
#endif
