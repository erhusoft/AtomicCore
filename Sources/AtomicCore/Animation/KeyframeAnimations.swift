import Foundation

/// A transition that does not modify the view during transitions (`SwiftUI.IdentityTransition`).
public struct IdentityTransition: Equatable, Sendable {
    public init() {}
}

// MARK: - Resolved keyframes

/// How one keyframe reaches its value.
enum _KeyframeKind<Value: Animatable> {
    case linear(UnitCurve)
    case cubic(startVelocity: Value?, endVelocity: Value?)
    case spring(Spring, startVelocity: Value?)
    case move
}

/// One keyframe of a track: the value it reaches, how, and in how long.
struct _KeyframeSegment<Value: Animatable> {
    var value: Value
    var duration: Double
    var kind: _KeyframeKind<Value>
}

/// The keyframes of one track, in order (`SwiftUI._ResolvedKeyframeTrackContent`).
public struct _ResolvedKeyframeTrackContent<Value: Animatable>: @unchecked Sendable {
    var segments: [_KeyframeSegment<Value>] = []

    public init() {}

    var duration: Double { segments.reduce(0) { $0 + $1.duration } }

    /// The value of the track `time` seconds after it starts from `start`.
    func value(from start: Value, at time: Double) -> Value {
        var previous = start
        var beforePrevious = start
        var elapsed = 0.0
        for (index, segment) in segments.enumerated() {
            if case .move = segment.kind {
                beforePrevious = previous
                previous = segment.value
                continue
            }
            guard time < elapsed + segment.duration else {
                elapsed += segment.duration
                beforePrevious = previous
                previous = segment.value
                continue
            }
            let progress = segment.duration > 0 ? max(0, time - elapsed) / segment.duration : 1
            let next = segments.indices.contains(index + 1) ? segments[index + 1].value : segment.value
            return Self.interpolate(segment, from: previous, before: beforePrevious, after: next,
                                    progress: progress, time: max(0, time - elapsed))
        }
        return previous
    }

    private static func interpolate(
        _ segment: _KeyframeSegment<Value>, from start: Value, before: Value, after: Value, progress: Double, time: Double
    ) -> Value {
        let from = start.animatableData
        let to = segment.value.animatableData
        var result = segment.value
        switch segment.kind {
        case let .linear(curve):
            result.animatableData = from + (to - from).scaled(by: curve.value(at: progress))
        case let .cubic(startVelocity, endVelocity):
            // A Hermite curve whose slopes, unless given, point from the keyframe before to the one after, so
            // consecutive cubic keyframes meet without a corner.
            let startSlope = startVelocity.map { $0.animatableData.scaled(by: segment.duration) }
                ?? (to - before.animatableData).scaled(by: 0.5)
            let endSlope = endVelocity.map { $0.animatableData.scaled(by: segment.duration) }
                ?? (after.animatableData - from).scaled(by: 0.5)
            let t = progress, t2 = t * t, t3 = t2 * t
            result.animatableData = from.scaled(by: 2 * t3 - 3 * t2 + 1)
                + startSlope.scaled(by: t3 - 2 * t2 + t)
                + to.scaled(by: -2 * t3 + 3 * t2)
                + endSlope.scaled(by: t3 - t2)
        case let .spring(spring, _):
            result.animatableData = from + (to - from).scaled(
                by: spring.value(fromValue: 0, toValue: 1, initialVelocity: 0, time: time))
        case .move:
            break
        }
        return result
    }
}

/// The tracks of a set of keyframes, each one changing part of the value (`SwiftUI._ResolvedKeyframes`).
public struct _ResolvedKeyframes<Value>: @unchecked Sendable {
    struct Track {
        var duration: Double
        var apply: (inout Value, Double) -> Void
    }

    var tracks: [Track] = []

    public init() {}

    var duration: Double { tracks.map(\.duration).max() ?? 0 }

    func value(from initialValue: Value, at time: Double) -> Value {
        var value = initialValue
        for track in tracks { track.apply(&value, time) }
        return value
    }
}

// MARK: - Track content

/// Content of a keyframe track: keyframes, or groups of them (`SwiftUI.KeyframeTrackContent`).
public protocol KeyframeTrackContent<Value> {
    associatedtype Value: Animatable = Self.Body.Value
    associatedtype Body: KeyframeTrackContent

    @KeyframeTrackContentBuilder<Self.Value> var body: Self.Body { get }
    func _resolve(into resolved: inout _ResolvedKeyframeTrackContent<Self.Value>)
}

extension KeyframeTrackContent where Self.Value == Self.Body.Value {
    public func _resolve(into resolved: inout _ResolvedKeyframeTrackContent<Self.Value>) {
        body._resolve(into: &resolved)
    }
}

/// A keyframe that is its own content.
protocol _KeyframeLeaf: KeyframeTrackContent {
    var segment: _KeyframeSegment<Value> { get }
}

/// A keyframe that reaches its value along a timing curve, linear by default (`SwiftUI.LinearKeyframe`).
public struct LinearKeyframe<Value: Animatable>: _KeyframeLeaf, @unchecked Sendable {
    public var toValue: Value
    public var duration: Double
    public var timingCurve: UnitCurve

    public init(_ to: Value, duration: TimeInterval, timingCurve: UnitCurve = .linear) {
        self.toValue = to
        self.duration = duration
        self.timingCurve = timingCurve
    }

    var segment: _KeyframeSegment<Value> { .init(value: toValue, duration: duration, kind: .linear(timingCurve)) }

    public var body: Self { return self }

    public func _resolve(into resolved: inout _ResolvedKeyframeTrackContent<Value>) {
        resolved.segments.append(segment)
    }

}

/// A keyframe that reaches its value along a smooth curve through its neighbours (`SwiftUI.CubicKeyframe`).
public struct CubicKeyframe<Value: Animatable>: _KeyframeLeaf, @unchecked Sendable {
    public var toValue: Value
    public var duration: Double
    public var startVelocity: Value?
    public var endVelocity: Value?

    public init(_ to: Value, duration: TimeInterval, startVelocity: Value? = nil, endVelocity: Value? = nil) {
        self.toValue = to
        self.duration = duration
        self.startVelocity = startVelocity
        self.endVelocity = endVelocity
    }

    var segment: _KeyframeSegment<Value> {
        .init(value: toValue, duration: duration, kind: .cubic(startVelocity: startVelocity, endVelocity: endVelocity))
    }

    public var body: Self { return self }

    public func _resolve(into resolved: inout _ResolvedKeyframeTrackContent<Value>) {
        resolved.segments.append(segment)
    }

}

/// A keyframe that reaches its value with a spring; without a duration it lasts until the spring settles
/// (`SwiftUI.SpringKeyframe`).
public struct SpringKeyframe<Value: Animatable>: _KeyframeLeaf, @unchecked Sendable {
    public var toValue: Value
    public var duration: Double?
    public var spring: Spring
    public var startVelocity: Value?

    public init(_ to: Value, duration: TimeInterval? = nil, spring: Spring = Spring(), startVelocity: Value? = nil) {
        self.toValue = to
        self.duration = duration
        self.spring = spring
        self.startVelocity = startVelocity
    }

    var segment: _KeyframeSegment<Value> {
        .init(value: toValue, duration: duration ?? spring.settlingDuration(),
              kind: .spring(spring, startVelocity: startVelocity))
    }

    public var body: Self { return self }

    public func _resolve(into resolved: inout _ResolvedKeyframeTrackContent<Value>) {
        resolved.segments.append(segment)
    }

}

/// A keyframe that jumps to its value at once (`SwiftUI.MoveKeyframe`).
public struct MoveKeyframe<Value: Animatable>: _KeyframeLeaf, @unchecked Sendable {
    public var toValue: Value

    public init(_ to: Value) {
        self.toValue = to
    }

    var segment: _KeyframeSegment<Value> { .init(value: toValue, duration: 0, kind: .move) }

    public var body: Self { return self }

    public func _resolve(into resolved: inout _ResolvedKeyframeTrackContent<Value>) {
        resolved.segments.append(segment)
    }

}

/// Keyframes gathered by `KeyframeTrackContentBuilder`, played one after another.
public struct _KeyframeSequence<Value: Animatable>: KeyframeTrackContent, @unchecked Sendable {
    var segments: [_KeyframeSegment<Value>]

    public var body: Self { return self }

    public func _resolve(into resolved: inout _ResolvedKeyframeTrackContent<Value>) {
        resolved.segments += segments
    }
}

/// Builds the keyframes of a track (`SwiftUI.KeyframeTrackContentBuilder`).
@resultBuilder
public struct KeyframeTrackContentBuilder<Value: Animatable> {
    static func erase<K: KeyframeTrackContent>(_ content: K) -> _KeyframeSequence<Value> where K.Value == Value {
        var resolved = _ResolvedKeyframeTrackContent<Value>()
        content._resolve(into: &resolved)
        return _KeyframeSequence(segments: resolved.segments)
    }

    public static func buildExpression<K: KeyframeTrackContent>(_ content: K) -> K where K.Value == Value { content }

    public static func buildBlock() -> _KeyframeSequence<Value> { _KeyframeSequence(segments: []) }

    public static func buildPartialBlock<K: KeyframeTrackContent>(first: K) -> K where K.Value == Value { first }

    public static func buildPartialBlock<A: KeyframeTrackContent, N: KeyframeTrackContent>(
        accumulated: A, next: N
    ) -> _KeyframeSequence<Value> where A.Value == Value, N.Value == Value {
        _KeyframeSequence(segments: erase(accumulated).segments + erase(next).segments)
    }

    public static func buildArray<K: KeyframeTrackContent>(_ parts: [K]) -> _KeyframeSequence<Value>
    where K.Value == Value {
        _KeyframeSequence(segments: parts.flatMap { erase($0).segments })
    }

    public static func buildOptional<K: KeyframeTrackContent>(_ part: K?) -> _KeyframeSequence<Value>
    where K.Value == Value {
        part.map(erase) ?? _KeyframeSequence(segments: [])
    }

    public static func buildEither<K: KeyframeTrackContent>(first part: K) -> _KeyframeSequence<Value>
    where K.Value == Value { erase(part) }

    public static func buildEither<K: KeyframeTrackContent>(second part: K) -> _KeyframeSequence<Value>
    where K.Value == Value { erase(part) }

    public static func buildLimitedAvailability<K: KeyframeTrackContent>(_ part: K) -> _KeyframeSequence<Value>
    where K.Value == Value { erase(part) }
}

// MARK: - Keyframes

/// Keyframes for the parts of a value, in tracks played side by side (`SwiftUI.Keyframes`).
public protocol Keyframes<Value> {
    associatedtype Value = Self.Body.Value
    associatedtype Body: Keyframes

    @KeyframesBuilder<Self.Value> var body: Self.Body { get }
    func _resolve(into resolved: inout _ResolvedKeyframes<Self.Value>, initialValue: Self.Value,
                  initialVelocity: Self.Value?)
}

extension Keyframes where Self.Value == Self.Body.Value {
    public func _resolve(into resolved: inout _ResolvedKeyframes<Self.Value>, initialValue: Self.Value,
                         initialVelocity: Self.Value?) {
        body._resolve(into: &resolved, initialValue: initialValue, initialVelocity: initialVelocity)
    }
}

/// No keyframes (`SwiftUI.EmptyKeyframes`).
public struct EmptyKeyframes<Value>: Keyframes {
    public init() {}

    public var body: Self { return self }

    public func _resolve(into resolved: inout _ResolvedKeyframes<Value>, initialValue: Value, initialVelocity: Value?) {}
}

/// The keyframes of one property of `Root`, the one at `keyPath` (`SwiftUI.KeyframeTrack`).
public struct KeyframeTrack<Root, TrackValue: Animatable, Content: KeyframeTrackContent>: Keyframes
where Content.Value == TrackValue {
    public typealias Value = Root

    let keyPath: WritableKeyPath<Root, TrackValue>
    let content: Content

    public init(_ keyPath: WritableKeyPath<Root, TrackValue>,
                @KeyframeTrackContentBuilder<TrackValue> content: () -> Content) {
        self.keyPath = keyPath
        self.content = content()
    }

    public var body: Self { return self }

    public func _resolve(into resolved: inout _ResolvedKeyframes<Root>, initialValue: Root, initialVelocity: Root?) {
        var track = _ResolvedKeyframeTrackContent<TrackValue>()
        content._resolve(into: &track)
        let start = initialValue[keyPath: keyPath]
        let keyPath = keyPath
        resolved.tracks.append(.init(duration: track.duration) { value, time in
            value[keyPath: keyPath] = track.value(from: start, at: time)
        })
    }
}

extension KeyframeTrack where Root == TrackValue {
    /// The keyframes of the whole value.
    public init(@KeyframeTrackContentBuilder<Root> content: () -> Content) {
        self.init(\.self, content: content)
    }
}

extension _KeyframeSequence: Keyframes {
    /// Plays the keyframes as one track of the whole value.
    public func _resolve(into resolved: inout _ResolvedKeyframes<Value>, initialValue: Value, initialVelocity: Value?) {
        KeyframeTrack(\.self) { self }._resolve(into: &resolved, initialValue: initialValue,
                                                 initialVelocity: initialVelocity)
    }
}

/// Tracks gathered by `KeyframesBuilder`.
public struct _KeyframeTracks<Value>: Keyframes, @unchecked Sendable {
    var parts: [(inout _ResolvedKeyframes<Value>, Value, Value?) -> Void]

    public var body: Self { return self }

    public func _resolve(into resolved: inout _ResolvedKeyframes<Value>, initialValue: Value, initialVelocity: Value?) {
        for part in parts { part(&resolved, initialValue, initialVelocity) }
    }
}

/// Builds keyframes from tracks, or from the keyframes of a whole value (`SwiftUI.KeyframesBuilder`).
@resultBuilder
public struct KeyframesBuilder<Value> {
    static func erase<K: Keyframes>(_ keyframes: K) -> _KeyframeTracks<Value> where K.Value == Value {
        _KeyframeTracks(parts: [{ keyframes._resolve(into: &$0, initialValue: $1, initialVelocity: $2) }])
    }

    public static func buildExpression<K: Keyframes>(_ keyframes: K) -> K where K.Value == Value { keyframes }

    /// Keyframes of the whole value; those next to each other make one track, played in order.
    public static func buildExpression<K: KeyframeTrackContent>(_ content: K) -> _KeyframeSequence<Value>
    where K.Value == Value {
        KeyframeTrackContentBuilder.erase(content)
    }

    public static func buildPartialBlock(
        accumulated: _KeyframeSequence<Value>, next: _KeyframeSequence<Value>
    ) -> _KeyframeSequence<Value> where Value: Animatable {
        _KeyframeSequence(segments: accumulated.segments + next.segments)
    }

    public static func buildArray(_ parts: [_KeyframeSequence<Value>]) -> _KeyframeSequence<Value>
    where Value: Animatable {
        _KeyframeSequence(segments: parts.flatMap(\.segments))
    }

    public static func buildOptional(_ part: _KeyframeSequence<Value>?) -> _KeyframeSequence<Value>
    where Value: Animatable {
        part ?? _KeyframeSequence(segments: [])
    }

    public static func buildEither(first part: _KeyframeSequence<Value>) -> _KeyframeSequence<Value>
    where Value: Animatable { part }

    public static func buildEither(second part: _KeyframeSequence<Value>) -> _KeyframeSequence<Value>
    where Value: Animatable { part }

    public static func buildBlock() -> EmptyKeyframes<Value> { EmptyKeyframes() }

    public static func buildPartialBlock<K: Keyframes>(first: K) -> K where K.Value == Value { first }

    public static func buildPartialBlock<A: Keyframes, N: Keyframes>(accumulated: A, next: N) -> _KeyframeTracks<Value>
    where A.Value == Value, N.Value == Value {
        _KeyframeTracks(parts: erase(accumulated).parts + erase(next).parts)
    }

    public static func buildArray<K: Keyframes>(_ parts: [K]) -> _KeyframeTracks<Value> where K.Value == Value {
        _KeyframeTracks(parts: parts.flatMap { erase($0).parts })
    }

    public static func buildOptional<K: Keyframes>(_ part: K?) -> _KeyframeTracks<Value> where K.Value == Value {
        part.map(erase) ?? _KeyframeTracks(parts: [])
    }

    public static func buildEither<K: Keyframes>(first part: K) -> _KeyframeTracks<Value> where K.Value == Value {
        erase(part)
    }

    public static func buildEither<K: Keyframes>(second part: K) -> _KeyframeTracks<Value> where K.Value == Value {
        erase(part)
    }

    public static func buildLimitedAvailability<K: Keyframes>(_ part: K) -> _KeyframeTracks<Value>
    where K.Value == Value { erase(part) }
}

/// The values a set of keyframes takes over time, starting from `initialValue` (`SwiftUI.KeyframeTimeline`).
public struct KeyframeTimeline<Value>: @unchecked Sendable {
    private let initialValue: Value
    private let resolved: _ResolvedKeyframes<Value>

    public init(initialValue: Value, @KeyframesBuilder<Value> content: () -> some Keyframes<Value>) {
        self.init(initialValue: initialValue, keyframes: content())
    }

    init(initialValue: Value, keyframes: some Keyframes<Value>) {
        self.initialValue = initialValue
        var resolved = _ResolvedKeyframes<Value>()
        keyframes._resolve(into: &resolved, initialValue: initialValue, initialVelocity: nil)
        self.resolved = resolved
    }

    /// How long the longest track lasts.
    public var duration: TimeInterval { resolved.duration }

    /// The value `time` seconds in; before the start it is the initial value, after the end the last one.
    public func value(time: Double) -> Value {
        resolved.value(from: initialValue, at: max(0, time))
    }

    /// The value at `progress` of the way through, from 0 to 1.
    public func value(progress: Double) -> Value {
        value(time: duration * min(1, max(0, progress)))
    }
}

// MARK: - Animator

/// A view whose content follows a value along keyframes (`SwiftUI.KeyframeAnimator`).
///
/// Without a trigger the keyframes start again from `initialValue` each time they end, for as long as the view is
/// shown, unless `repeating` is false. With a trigger the view shows `initialValue` and, each time the trigger
/// changes, plays the keyframes from the value it shows and keeps their last value.
public struct KeyframeAnimator<Value, KeyframePath: Keyframes, Content: View>: _RemoveGlobalActorIsolation, View where KeyframePath.Value == Value {
    public let initialValue: Value
    public let repeating: Bool
    private let trigger: _PhaseTrigger?
    private let content: (Value) -> Content
    private let keyframes: (Value) -> KeyframePath

    public init(
        initialValue: Value,
        repeating: Bool = true,
        @ViewBuilder content: @escaping (Value) -> Content,
        @KeyframesBuilder<Value> keyframes: @escaping (Value) -> KeyframePath
    ) {
        self.initialValue = initialValue
        self.repeating = repeating
        self.trigger = nil
        self.content = content
        self.keyframes = keyframes
    }

    public init(
        initialValue: Value,
        trigger: some Equatable,
        @ViewBuilder content: @escaping (Value) -> Content,
        @KeyframesBuilder<Value> keyframes: @escaping (Value) -> KeyframePath
    ) {
        self.initialValue = initialValue
        self.repeating = false
        self.trigger = _PhaseTrigger(trigger)
        self.content = content
        self.keyframes = keyframes
    }

    public var body: some View {
        _KeyframeRunner(initialValue: initialValue, repeating: repeating, trigger: trigger, content: content,
                        keyframes: keyframes)
    }
}

/// The value a keyframe animator shows, kept in state so it survives updates.
private final class _KeyframeClock<Value> {
    var value: Value?
    var hasAppeared = false
}

/// Plays the keyframes from a task, one value a frame.
private struct _KeyframeRunner<Value, KeyframePath: Keyframes, Content: View>: _RemoveGlobalActorIsolation, View where KeyframePath.Value == Value {
    let initialValue: Value
    let repeating: Bool
    let trigger: _PhaseTrigger?
    let content: (Value) -> Content
    let keyframes: (Value) -> KeyframePath
    @State private var clock = _KeyframeClock<Value>()
    /// Changed each frame, so the content is made again with the clock's value.
    @State private var frame = 0

    var body: some View {
        _ = frame
        return content(clock.value ?? initialValue).task(id: trigger) {
            await run()
        }
    }

    nonisolated(nonsending) private func run() async {
        if trigger != nil {
            guard clock.hasAppeared else { clock.hasAppeared = true; return }
            await play(from: clock.value ?? initialValue)
        } else {
            repeat {
                await play(from: initialValue)
            } while repeating && !Task.isCancelled
        }
    }

    /// Shows the keyframes' value each frame until they end, then their last value.
    nonisolated(nonsending) private func play(from start: Value) async {
        let timeline = KeyframeTimeline(initialValue: start, keyframes: keyframes(start))
        let began = Date()
        while !Task.isCancelled {
            let time = Date().timeIntervalSince(began)
            clock.value = timeline.value(time: time)
            frame &+= 1
            if time >= timeline.duration { return }
            try? await Task.sleep(nanoseconds: 1_000_000_000 / 60)
        }
    }
}

nonisolated extension View {
    /// Plays keyframes over and over, handing their value to `content` with this view
    /// (`SwiftUI.View.keyframeAnimator(initialValue:repeating:content:keyframes:)`).
    nonisolated public func keyframeAnimator<Value>(
        initialValue: Value,
        repeating: Bool = true,
        @ViewBuilder content: @escaping (PlaceholderContentView<Self>, Value) -> some View,
        @KeyframesBuilder<Value> keyframes: @escaping (Value) -> some Keyframes<Value>
    ) -> some View {
        let placeholder = PlaceholderContentView<Self>(self)
        return KeyframeAnimator(initialValue: initialValue, repeating: repeating,
                                content: { content(placeholder, $0) }, keyframes: keyframes)
    }

    /// Plays keyframes each time `trigger` changes, handing their value to `content` with this view
    /// (`SwiftUI.View.keyframeAnimator(initialValue:trigger:content:keyframes:)`).
    nonisolated public func keyframeAnimator<Value>(
        initialValue: Value,
        trigger: some Equatable,
        @ViewBuilder content: @escaping (PlaceholderContentView<Self>, Value) -> some View,
        @KeyframesBuilder<Value> keyframes: @escaping (Value) -> some Keyframes<Value>
    ) -> some View {
        let placeholder = PlaceholderContentView<Self>(self)
        return KeyframeAnimator(initialValue: initialValue, trigger: trigger,
                                content: { content(placeholder, $0) }, keyframes: keyframes)
    }
}
