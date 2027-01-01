// What a thread keeps for itself, and whether it is the main one, at the cost they have on the Mac. On Windows,
// Foundation's `Thread.current.threadDictionary` costs some 700 ns a read and `Thread.isMainThread` some 1600, a call to
// the system each time, where the storage of the system for each thread costs one or two.
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif os(Windows)
import WinSDK
#endif
import Foundation

/// A value of each thread, kept where the system keeps them: a key of pthreads, or a slot of fiber storage on Windows.
/// What a thread still has when it ends is let go of.
public final class ThreadLocal<Value>: @unchecked Sendable {
    private final class Box {
        var value: Value
        init(_ value: Value) { self.value = value }
    }

    private let slot = Slot()

    public init() {}

    /// The value of the thread that asks, or `nil` when it has none.
    public var value: Value? {
        get {
            guard let pointer = slot.value else { return nil }
            return Unmanaged<Box>.fromOpaque(pointer).takeUnretainedValue().value
        }
        set {
            let old = slot.value
            if let old, let newValue {
                Unmanaged<Box>.fromOpaque(old).takeUnretainedValue().value = newValue
                return
            }
            slot.value = newValue.map { Unmanaged.passRetained(Box($0)).toOpaque() }
            if let old { Unmanaged<Box>.fromOpaque(old).release() }
        }
    }

    deinit {
        preconditionFailure("A ThreadLocal lives as long as the program: the threads still hold what it gave them")
    }
}

/// Whether the code runs in the main thread.
public enum MainThread {
    #if os(Windows)
    private static let answer = ThreadLocal<Bool>()
    #endif

    /// What `Thread.isMainThread` says. On Windows it is asked once for each thread, since a thread never becomes another.
    public static var isCurrent: Bool {
        #if os(Windows)
        if let known = answer.value { return known }
        let isMain = Thread.isMainThread
        answer.value = isMain
        return isMain
        #else
        Thread.isMainThread
        #endif
    }
}

/// A slot of the system for a pointer in each thread, which releases the object it points to when the thread ends.
private struct Slot: @unchecked Sendable {
    #if os(Windows)
    private let index: DWORD

    init() {
        index = FlsAlloc { pointer in
            guard let pointer else { return }
            Unmanaged<AnyObject>.fromOpaque(pointer).release()
        }
        precondition(index != FLS_OUT_OF_INDEXES, "No thread slots left")
    }

    var value: UnsafeMutableRawPointer? {
        get { FlsGetValue(index) }
        nonmutating set { FlsSetValue(index, newValue) }
    }
    #else
    private let key: pthread_key_t

    init() {
        var key = pthread_key_t()
        guard pthread_key_create(&key, { Unmanaged<AnyObject>.fromOpaque($0).release() }) == 0 else {
            preconditionFailure("No thread keys left")
        }
        self.key = key
    }

    var value: UnsafeMutableRawPointer? {
        get { pthread_getspecific(key) }
        nonmutating set { pthread_setspecific(key, newValue) }
    }
    #endif
}
