#if !canImport(Combine)
import Foundation

/// A publisher that does not begin until it is told to.
public protocol ConnectablePublisher<Output, Failure>: Publisher {
    func connect() -> any Cancellable
}

extension ConnectablePublisher {
    /// Begins with the first subscriber and stops when the last one goes.
    public func autoconnect() -> Publishers.Autoconnect<Self> { Publishers.Autoconnect(upstream: self) }
}

public enum Publishers {
    public final class Autoconnect<Upstream: ConnectablePublisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        private let lock = NSLock()
        private var count = 0
        private var connection: (any Cancellable)?

        init(upstream: Upstream) { self.upstream = upstream }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
            AnyPublisher<Output, Failure> { [self] value, completion in
                let subscription = upstream.sink(receiveCompletion: completion, receiveValue: value)
                lock.lock()
                count += 1
                if count == 1 { connection = upstream.connect() }
                lock.unlock()
                return AnyCancellable { [self] in
                    subscription.cancel()
                    lock.lock()
                    count -= 1
                    let ended = count == 0 ? connection : nil
                    if count == 0 { connection = nil }
                    lock.unlock()
                    ended?.cancel()
                }
            }.receive(subscriber: subscriber)
        }
    }
}

extension Timer {
    /// Sends the date each time that some seconds go by.
    public static func publish(every interval: TimeInterval, tolerance: TimeInterval? = nil, on runLoop: RunLoop,
                               in mode: RunLoop.Mode) -> TimerPublisher {
        TimerPublisher(interval: interval, tolerance: tolerance, runLoop: runLoop, mode: mode)
    }

    public final class TimerPublisher: ConnectablePublisher {
        public typealias Output = Date
        public typealias Failure = Never
        public let interval: TimeInterval
        public let tolerance: TimeInterval?
        public let runLoop: RunLoop
        public let mode: RunLoop.Mode
        private let listeners = Listeners<Date, Never>()

        init(interval: TimeInterval, tolerance: TimeInterval?, runLoop: RunLoop, mode: RunLoop.Mode) {
            self.interval = interval
            self.tolerance = tolerance
            self.runLoop = runLoop
            self.mode = mode
        }

        public func receive<S: Subscriber>(subscriber: S) where S.Input == Date, S.Failure == Never {
            listeners.add(subscriber)
        }

        public func connect() -> any Cancellable {
            let listeners = listeners
            let timer = Timer(timeInterval: interval, repeats: true) { listeners.send($0.fireDate) }
            if let tolerance { timer.tolerance = tolerance }
            runLoop.add(timer, forMode: mode)
            return AnyCancellable { timer.invalidate() }
        }
    }
}

extension NotificationCenter {
    /// Sends the notifications with a name.
    public func publisher(for name: Notification.Name, object: AnyObject? = nil) -> AnyPublisher<Notification, Never> {
        AnyPublisher { [self] value, _ in
            nonisolated(unsafe) let value = value
            let token = addObserver(forName: name, object: object, queue: nil) { value($0) }
            return AnyCancellable { [self] in removeObserver(token) }
        }
    }
}
#endif
