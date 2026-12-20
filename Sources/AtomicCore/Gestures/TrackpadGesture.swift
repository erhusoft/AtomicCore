/// The two continuous trackpad gestures that a host can deliver.
public enum _TrackpadGestureKind: Hashable, Sendable {
    case magnification
    case rotation
}

@_spi(Host) public enum _TrackpadGesturePhase: Sendable {
    case began, changed, ended, cancelled
}

/// Converts the host's accumulated magnification factor or angle in degrees to a gesture's value.
public struct _TrackpadSettings {
    let kind: _TrackpadGestureKind
    let minimumDelta: Double
    let changed: (Double) -> Void
    let ended: (Double) -> Void

    public init(kind: _TrackpadGestureKind, minimumDelta: Double,
                changed: @escaping (Double) -> Void, ended: @escaping (Double) -> Void) {
        self.kind = kind
        self.minimumDelta = max(0, minimumDelta)
        self.changed = changed
        self.ended = ended
    }
}

public protocol _TrackpadGestureProviding<Value>: Gesture {
    func _trackpad(changed: @escaping (Value) -> Void, ended: @escaping (Value) -> Void) -> _TrackpadSettings?
}

func trackpadSettings<G: Gesture>(
    for gesture: G, changed: @escaping (G.Value) -> Void, ended: @escaping (G.Value) -> Void
) -> _TrackpadSettings? {
    (gesture as? any _TrackpadGestureProviding<G.Value>)?._trackpad(changed: changed, ended: ended)
}

extension _ChangedGesture: _TrackpadGestureProviding {
    public func _trackpad(changed: @escaping (Value) -> Void, ended: @escaping (Value) -> Void) -> _TrackpadSettings? {
        trackpadSettings(for: gesture, changed: { value in
            action(value)
            changed(value)
        }, ended: ended)
    }
}

extension _EndedGesture: _TrackpadGestureProviding {
    public func _trackpad(changed: @escaping (Value) -> Void, ended: @escaping (Value) -> Void) -> _TrackpadSettings? {
        trackpadSettings(for: gesture, changed: changed, ended: { value in
            action(value)
            ended(value)
        })
    }
}

extension _MapGesture: _TrackpadGestureProviding {
    public func _trackpad(changed: @escaping (Value) -> Void, ended: @escaping (Value) -> Void) -> _TrackpadSettings? {
        trackpadSettings(for: gesture, changed: { changed(transform($0)) }, ended: { ended(transform($0)) })
    }
}

extension AnyGesture: _TrackpadGestureProviding {
    public func _trackpad(changed: @escaping (Value) -> Void, ended: @escaping (Value) -> Void) -> _TrackpadSettings? {
        trackpad(changed, ended)
    }
}
