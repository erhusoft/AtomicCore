import struct AtomicGraphics.CGPoint
import Foundation

public enum _SpatialPointerPhase: Sendable {
    case began, changed, ended, cancelled
}

/// A sample supplied by the view host, with coordinates fixed at the start of the interaction.
public struct _SpatialPointerSample: Sendable {
    public let phase: _SpatialPointerPhase
    public let time: Double
    public let id: UUID
    public let location: LayoutPoint
    public let startLocation: LayoutPoint
    /// How much it moves in a second, for those that measure it.
    public var velocity = LayoutSize.zero

    public var date: Date {
        Date(timeIntervalSinceNow: time - ProcessInfo.processInfo.systemUptime)
    }
}

struct GesturePointerEvent {
    let phase: _SpatialPointerPhase
    let point: LayoutPoint
    let start: LayoutPoint
    let time: Double
    let id: UUID
    let inside: Bool
    let convert: (LayoutPoint, CoordinateSpace) -> LayoutPoint

    func sample(in space: CoordinateSpace) -> _SpatialPointerSample {
        _SpatialPointerSample(phase: phase, time: time, id: id,
                              location: convert(point, space), startLocation: convert(start, space))
    }
}

enum GestureInput {
    case pointer(GesturePointerEvent)
    case trackpad(TrackpadEvent)
    case clock(Double)
    case cancel

    var endsInput: Bool {
        switch self {
        case let .pointer(event): event.phase == .ended || event.phase == .cancelled
        case let .trackpad(event): event.phase == .ended || event.phase == .cancelled
        default: false
        }
    }
}

enum GestureStatus<Value> {
    /// Not recognized yet. Some gestures already have a value then, as a press while it is held.
    case waiting(deadline: Double? = nil, value: Value? = nil)
    case active(Value, changed: Bool = true)
    case ended(Value, changed: Bool)
    case failed

    var value: Value? {
        switch self {
        case let .active(value, _), let .ended(value, _): value
        default: nil
        }
    }

    /// The value so far, even of a gesture that is not recognized yet.
    var currentValue: Value? {
        if case let .waiting(_, value) = self { return value }
        return value
    }

    var isTerminal: Bool {
        switch self {
        case .ended, .failed: true
        default: false
        }
    }

    var changedValue: Value? {
        switch self {
        case let .active(value, true), let .ended(value, true): value
        case let .waiting(_, value): value
        default: nil
        }
    }

    var deadline: Double? {
        if case let .waiting(deadline, _) = self { return deadline }
        return nil
    }

    func map<T>(_ transform: (Value) -> T) -> GestureStatus<T> {
        switch self {
        case let .waiting(deadline, value): .waiting(deadline: deadline, value: value.map(transform))
        case let .active(value, changed): .active(transform(value), changed: changed)
        case let .ended(value, changed): .ended(transform(value), changed: changed)
        case .failed: .failed
        }
    }
}

struct GestureUpdate<Value> {
    let status: GestureStatus<Value>
    var actions: [() -> Void] = []
    var deadline: Double?

    func map<T>(_ transform: (Value) -> T) -> GestureUpdate<T> {
        GestureUpdate<T>(status: status.map(transform), actions: actions, deadline: deadline)
    }
}

/// Each mounted interaction gets independent recognizer state. Actions stay separate from recognition
/// so an exclusive gesture can discard its losing branch without running its callbacks.
final class GestureMachine<Value> {
    private let receive: (GestureInput) -> GestureUpdate<Value>?
    private(set) var status: GestureStatus<Value> = .waiting()
    private(set) var started = false
    private(set) var deadline: Double?

    init(_ receive: @escaping (GestureInput) -> GestureUpdate<Value>?) {
        self.receive = receive
    }

    func step(_ input: GestureInput) -> GestureUpdate<Value>? {
        guard !status.isTerminal else { return nil }
        if let update = receive(input) {
            started = true
            status = update.status
            deadline = status.isTerminal ? nil : update.deadline ?? status.deadline
            return update
        }
        if case .cancel = input { status = .failed; deadline = nil }
        return nil
    }

    func failIfIdle() {
        if !started { status = .failed }
    }
}

struct GestureInputs {
    var pointer = false
    var trackpad: Set<_TrackpadGestureKind> = []
    /// The keys without which it cannot begin.
    var modifiers: EventModifiers = []

    func union(_ other: Self) -> Self {
        Self(pointer: pointer || other.pointer, trackpad: trackpad.union(other.trackpad),
             modifiers: modifiers.intersection(other.modifiers))
    }

    var takesPointer: Bool { pointer && (modifiers.isEmpty || HeldKeys.current().isSuperset(of: modifiers)) }
}

public struct _GestureRecognition<Value> {
    let inputs: GestureInputs
    let make: () -> GestureMachine<Value>

    public static func drag(minimumDistance: Double, coordinateSpace: CoordinateSpace,
                            value: @escaping (_SpatialPointerSample) -> Value) -> Self {
        Self(inputs: GestureInputs(pointer: true)) {
            let distance = max(0, minimumDistance)
            var recognized = false
            /// Where it has been in the last tenth of a second.
            var recent: [(point: LayoutPoint, time: Double)] = []
            func sample(_ event: GesturePointerEvent) -> _SpatialPointerSample {
                var sample = event.sample(in: coordinateSpace)
                recent.removeAll { $0.time < event.time - 0.1 }
                recent.append((sample.location, event.time))
                let past = event.time - recent[0].time
                if past > 0 {
                    sample.velocity = LayoutSize(width: (sample.location.x - recent[0].point.x) / past,
                                                 height: (sample.location.y - recent[0].point.y) / past)
                }
                return sample
            }
            return GestureMachine { input in
                guard case let .pointer(event) = input else { return nil }
                if event.phase == .cancelled { return GestureUpdate(status: .failed) }
                let wasRecognized = recognized
                let sample = sample(event)
                recognized = recognized || event.point.squaredDistance(to: event.start) >= distance * distance
                if event.phase == .ended {
                    return GestureUpdate(status: recognized
                        ? .ended(value(sample), changed: !wasRecognized)
                        : .failed)
                }
                return GestureUpdate(status: recognized ? .active(value(sample)) : .waiting())
            }
        }
    }

    public static func spatialEvents(in coordinateSpace: CoordinateSpace,
                                     value: @escaping (_SpatialPointerSample) -> Value) -> Self {
        Self(inputs: GestureInputs(pointer: true)) {
            GestureMachine { input in
                guard case let .pointer(event) = input else { return nil }
                let sample = value(event.sample(in: coordinateSpace))
                switch event.phase {
                case .cancelled:
                    // Cancellation is delivered as a change, without completing the interaction successfully.
                    return GestureUpdate(status: .active(sample))
                case .ended: return GestureUpdate(status: .ended(sample, changed: false))
                case .began, .changed: return GestureUpdate(status: .active(sample))
                }
            }
        }
    }

    public static func spatialTap(count: Int, coordinateSpace: CoordinateSpace,
                                  value: @escaping (_SpatialPointerSample) -> Value) -> Self {
        Self(inputs: GestureInputs(pointer: true)) {
            let count = max(1, count)
            var tap = TapRecognizer()
            var taps = 0
            var deadline: Double?
            return GestureMachine { input in
                switch input {
                case let .pointer(event):
                    switch event.phase {
                    case .began:
                        tap = TapRecognizer()
                        tap.process(.down(event.point, time: event.time))
                        deadline = event.time + tap.maximumDuration
                    case .changed:
                        tap.process(.move(event.point, time: event.time))
                        if tap.failed || deadline.map({ event.time > $0 }) == true {
                            return GestureUpdate(status: .failed)
                        }
                    case .ended:
                        tap.process(.up(event.point, time: event.time))
                        guard event.inside, tap.recognized else { return GestureUpdate(status: .failed) }
                        taps += 1
                        if taps == count {
                            return GestureUpdate(status: .ended(value(event.sample(in: coordinateSpace)), changed: true))
                        }
                        deadline = event.time + 0.5
                    case .cancelled: return GestureUpdate(status: .failed)
                    }
                    return GestureUpdate(status: .waiting(deadline: deadline))
                case let .clock(time) where deadline.map({ time >= $0 }) == true:
                    return GestureUpdate(status: .failed)
                default: return nil
                }
            }
        }
    }
}

public protocol _GestureRecognitionProviding<Value>: _RemoveGlobalActorIsolation, Gesture {
    var _gestureRecognition: _GestureRecognition<Value>? { get }
}

/// Legacy taps and presses still use their existing host paths when attached on their own.
func declaredRecognition<G: Gesture>(for gesture: G) -> _GestureRecognition<G.Value>? {
    gestureRecognition(for: gesture, includeLegacy: false)
}

func gestureRecognition<G: Gesture>(for gesture: G, includeLegacy: Bool = true) -> _GestureRecognition<G.Value>? {
    if let wrapper = gesture as? any GestureRecognitionWrapper<G.Value> {
        return wrapper.recognition(includeLegacy: includeLegacy)
    }
    if let declared = (gesture as? any _GestureRecognitionProviding<G.Value>)?._gestureRecognition { return declared }
    if G.Body.self != Never.self { return bodyRecognition(for: gesture) }
    guard includeLegacy else { return nil }
    if let tap = gesture as? TapGesture, let value = () as? G.Value {
        return .spatialTap(count: tap.count, coordinateSpace: .local) { _ in value }
    }
    if let press = gesture as? _LongPressProviding, let value = true as? G.Value {
        return .longPress(press._longPress, value: value)
    }
    return nil
}

/// A gesture made of others is recognized as its body.
private func bodyRecognition<G: Gesture>(for gesture: G) -> _GestureRecognition<G.Value>? {
    guard let source = gestureRecognition(for: gesture.body) else { return nil }
    return _GestureRecognition(inputs: source.inputs) {
        let machine = source.make()
        return GestureMachine { machine.step($0)?.map { onMain({ G._value(ofBody: $0) }, $0) } }
    }
}

extension _GestureRecognition {
    static func longPress(_ settings: _LongPressSettings, value: Value) -> Self {
        Self(inputs: GestureInputs(pointer: true)) {
            var deadline: Double?
            func finish(_ status: GestureStatus<Value>, fired: Bool = false) -> GestureUpdate<Value> {
                deadline = nil
                return GestureUpdate(status: status, actions: [{
                    settings.pressing(false)
                    if fired { settings.action() }
                }])
            }
            return GestureMachine { input in
                switch input {
                case let .pointer(event):
                    if event.phase == .began {
                        guard settings.duration.isFinite, settings.distance.isFinite else {
                            return GestureUpdate(status: .failed)
                        }
                        deadline = event.time + max(0, settings.duration)
                        if settings.duration <= 0 {
                            return GestureUpdate(status: .ended(value, changed: true),
                                                 actions: [{ settings.pressing(true); settings.pressing(false); settings.action() }])
                        }
                        return GestureUpdate(status: .waiting(deadline: deadline, value: value),
                                             actions: [{ settings.pressing(true) }])
                    }
                    guard let due = deadline else { return nil }
                    let distance = max(0, settings.distance)
                    if event.phase == .cancelled || event.point.squaredDistance(to: event.start) > distance * distance { return finish(.failed) }
                    if event.time >= due { return finish(.ended(value, changed: true), fired: true) }
                    if event.phase == .ended { return finish(.failed) }
                case let .clock(time):
                    if let deadline, time >= deadline { return finish(.ended(value, changed: true), fired: true) }
                case .cancel:
                    if deadline != nil { return finish(.failed) }
                default: break
                }
                return nil
            }
        }
    }

    /// A pinch or a turn of the fingers on a trackpad, once it has changed as much as `minimumDelta`.
    public static func trackpad(_ kind: _TrackpadGestureKind, minimumDelta: Double,
                                value: @escaping (_TrackpadSample) -> Value) -> Self {
        Self(inputs: GestureInputs(trackpad: [kind])) {
            let neutral = kind == .magnification ? 1.0 : 0.0
            var total = neutral, velocity = 0.0
            var recognized = false
            var last: Double?
            return GestureMachine { input in
                guard case let .trackpad(event) = input, event.kind == kind else { return nil }
                if event.phase == .cancelled { return GestureUpdate(status: .failed) }
                let previous = total
                total = kind == .magnification ? total * max(0, 1 + event.delta) : total + event.delta
                let moved = total != previous
                if moved, let last, event.time > last { velocity = (total - previous) / (event.time - last) }
                last = event.time
                recognized = recognized || (moved && abs(total - neutral) >= max(0, minimumDelta))
                let isOver = event.phase == .ended
                guard recognized else { return GestureUpdate(status: isOver ? .failed : .waiting()) }
                let now = value(_TrackpadSample(value: total, velocity: velocity, time: event.time,
                                                startLocation: event.startLocation, startAnchor: event.startAnchor))
                if isOver { return GestureUpdate(status: .ended(now, changed: moved)) }
                return moved ? GestureUpdate(status: .active(now)) : nil
            }
        }
    }
}
