// Following a property of an object as it changes, with the names of key-value observing: the Foundation of Windows
// has no Objective-C runtime and so no key-value observing. Here a property is looked at again and again on the main
// queue, and the handler is told when its value is another.
#if !canImport(Darwin)
import Foundation
import Dispatch

/// What an observation tells of a change (`Foundation.NSKeyValueObservingOptions`).
public struct NSKeyValueObservingOptions: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }

    /// The value after the change.
    public static let new = NSKeyValueObservingOptions(rawValue: 1 << 0)
    /// The value before the change.
    public static let old = NSKeyValueObservingOptions(rawValue: 1 << 1)
    /// The handler is called once at once, with the value as it is.
    public static let initial = NSKeyValueObservingOptions(rawValue: 1 << 2)
    /// Also before each change. Here a change is seen once it happened, so the handler is never called before it.
    public static let prior = NSKeyValueObservingOptions(rawValue: 1 << 3)
}

/// A change of a property, as an observation tells it (`Foundation.NSKeyValueObservedChange`).
public struct NSKeyValueObservedChange<Value> {
    /// How the property changed (`Foundation.NSKeyValueChange`).
    public enum Kind: UInt, Sendable {
        case setting = 1
        case insertion = 2
        case removal = 3
        case replacement = 4
    }

    public let kind: Kind
    /// The value after the change, when the options ask for it.
    public let newValue: Value?
    /// The value before the change, when the options ask for it.
    public let oldValue: Value?
    public let indexes: IndexSet?
    public let isPrior: Bool
}

/// A property followed while this lives, or until it is invalidated (`Foundation.NSKeyValueObservation`).
open class NSKeyValueObservation: NSObject {
    private var timer: DispatchSourceTimer?

    init(timer: DispatchSourceTimer) {
        self.timer = timer
        super.init()
    }

    /// Stops following the property.
    open func invalidate() {
        timer?.cancel()
        timer = nil
    }

    deinit { invalidate() }
}

/// What can be observed by key paths (`Foundation._KeyValueCodingAndObserving`); every `NSObject` can.
public protocol _KeyValueCodingAndObserving {}

extension NSObject: _KeyValueCodingAndObserving {}

extension _KeyValueCodingAndObserving where Self: AnyObject {
    /// Calls `changeHandler` on the main queue each time the value at `keyPath` is another
    /// (`Foundation._KeyValueCodingAndObserving.observe(_:options:changeHandler:)`). The value is looked at sixty times
    /// a second; the object is not kept alive by this.
    public func observe<Value: Equatable>(
        _ keyPath: KeyPath<Self, Value>, options: NSKeyValueObservingOptions = [],
        changeHandler: @escaping (Self, NSKeyValueObservedChange<Value>) -> Void
    ) -> NSKeyValueObservation {
        let timer = DispatchSource.makeTimerSource(queue: .main)
        weak var object = self
        var last = self[keyPath: keyPath]
        if options.contains(.initial) {
            changeHandler(self, NSKeyValueObservedChange(kind: .setting, newValue: options.contains(.new) ? last : nil,
                                                         oldValue: nil, indexes: nil, isPrior: false))
        }
        timer.schedule(deadline: .now() + .milliseconds(16), repeating: .milliseconds(16))
        timer.setEventHandler {
            guard let object else { return }
            let value = object[keyPath: keyPath]
            guard value != last else { return }
            let old = last
            last = value
            changeHandler(object, NSKeyValueObservedChange(kind: .setting, newValue: options.contains(.new) ? value : nil,
                                                           oldValue: options.contains(.old) ? old : nil,
                                                           indexes: nil, isPrior: false))
        }
        timer.resume()
        return NSKeyValueObservation(timer: timer)
    }
}
#endif
