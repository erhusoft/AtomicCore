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
    case trackpad(_TrackpadGestureKind, _TrackpadGesturePhase, Double)
    case clock(Double)
    case cancel

    var endsInput: Bool {
        switch self {
        case let .pointer(event): event.phase == .ended || event.phase == .cancelled
        case let .trackpad(_, phase, _): phase == .ended || phase == .cancelled
        default: false
        }
    }
}

enum GestureStatus<Value> {
    case waiting(deadline: Double? = nil)
    case active(Value, changed: Bool = true)
    case ended(Value, changed: Bool)
    case failed

    var value: Value? {
        switch self {
        case let .active(value, _), let .ended(value, _): value
        default: nil
        }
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
        default: nil
        }
    }

    var deadline: Double? {
        if case let .waiting(deadline) = self { return deadline }
        return nil
    }

    func map<T>(_ transform: (Value) -> T) -> GestureStatus<T> {
        switch self {
        case let .waiting(deadline): .waiting(deadline: deadline)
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

    func union(_ other: Self) -> Self {
        Self(pointer: pointer || other.pointer, trackpad: trackpad.union(other.trackpad))
    }
}

public struct _GestureRecognition<Value> {
    let inputs: GestureInputs
    let make: () -> GestureMachine<Value>

    public static func drag(minimumDistance: Double, coordinateSpace: CoordinateSpace,
                            value: @escaping (_SpatialPointerSample) -> Value) -> Self {
        Self(inputs: GestureInputs(pointer: true)) {
            let distance = max(0, minimumDistance)
            var recognized = false
            return GestureMachine { input in
                guard case let .pointer(event) = input else { return nil }
                if event.phase == .cancelled { return GestureUpdate(status: .failed) }
                let dx = event.point.x - event.start.x
                let dy = event.point.y - event.start.y
                let wasRecognized = recognized
                recognized = recognized || dx * dx + dy * dy >= distance * distance
                if event.phase == .ended {
                    return GestureUpdate(status: recognized
                        ? .ended(value(event.sample(in: coordinateSpace)), changed: !wasRecognized)
                        : .failed)
                }
                return GestureUpdate(status: recognized ? .active(value(event.sample(in: coordinateSpace))) : .waiting())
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

public protocol _GestureRecognitionProviding<Value>: Gesture {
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
    guard includeLegacy else { return nil }
    if let tap = gesture as? TapGesture, let value = () as? G.Value {
        return .spatialTap(count: tap.count, coordinateSpace: .local) { _ in value }
    }
    if let press = gesture as? _LongPressProviding, let value = true as? G.Value {
        return .longPress(press._longPress, value: value)
    }
    return _GestureRecognition.trackpad(for: gesture)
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
                        return GestureUpdate(status: .waiting(deadline: deadline), actions: [{ settings.pressing(true) }])
                    }
                    guard let due = deadline else { return nil }
                    let dx = event.point.x - event.start.x
                    let dy = event.point.y - event.start.y
                    let distance = max(0, settings.distance)
                    if event.phase == .cancelled || dx * dx + dy * dy > distance * distance { return finish(.failed) }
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

    static func trackpad<G: Gesture>(for gesture: G) -> Self? where G.Value == Value {
        guard let prototype = trackpadSettings(for: gesture, changed: { _ in }, ended: { _ in }) else { return nil }
        return Self(inputs: GestureInputs(trackpad: [prototype.kind])) {
            var changed: Value?
            var ended: Value?
            var recognized = false
            let neutral = prototype.kind == .magnification ? 1.0 : 0.0
            var value = neutral
            guard let settings = trackpadSettings(for: gesture, changed: { changed = $0 }, ended: { ended = $0 }) else {
                return GestureMachine { _ in GestureUpdate(status: .failed) }
            }
            return GestureMachine { input in
                guard case let .trackpad(kind, phase, delta) = input, kind == settings.kind else { return nil }
                if phase == .cancelled { return GestureUpdate(status: .failed) }
                let previous = value
                value = kind == .magnification ? value * max(0, 1 + delta) : value + delta
                let moved = value != previous
                recognized = recognized || (moved && abs(value - neutral) >= settings.minimumDelta)
                guard recognized else { return GestureUpdate(status: phase == .ended ? .failed : .waiting()) }
                if phase == .ended {
                    settings.ended(value)
                    return ended.map { GestureUpdate(status: .ended($0, changed: moved)) }
                }
                if moved {
                    settings.changed(value)
                    return changed.map { GestureUpdate(status: .active($0)) }
                }
                return nil
            }
        }
    }
}
