import Foundation

/// A transition that does not modify the view during transitions (`SwiftUI.IdentityTransition`).
public struct IdentityTransition: Equatable, Sendable {
    public init() {}
}

/// A keyframe that interpolates linearly to the target value (`SwiftUI.LinearKeyframe`).
public struct LinearKeyframe<Value: Animatable>: @unchecked Sendable {
    public var toValue: Value
    public var duration: Double

    public init(_ toValue: Value, duration: Double = 0.25) {
        self.toValue = toValue
        self.duration = duration
    }
}

/// A keyframe that interpolates using a cubic curve (`SwiftUI.CubicKeyframe`).
public struct CubicKeyframe<Value: Animatable>: @unchecked Sendable {
    public var toValue: Value
    public var duration: Double

    public init(_ toValue: Value, duration: Double = 0.25) {
        self.toValue = toValue
        self.duration = duration
    }
}

/// A keyframe that interpolates using spring physics (`SwiftUI.SpringKeyframe`).
public struct SpringKeyframe<Value: Animatable>: @unchecked Sendable {
    public var toValue: Value
    public var duration: Double
    public var spring: Spring

    public init(_ toValue: Value, duration: Double = 0.25, spring: Spring = .snappy) {
        self.toValue = toValue
        self.duration = duration
        self.spring = spring
    }
}

/// A track of keyframes associated with a specific property (`SwiftUI.KeyframeTrack`).
public struct KeyframeTrack<Root, Value: Animatable>: @unchecked Sendable {
    public var keyPath: KeyPath<Root, Value>
    public var duration: Double

    public init(_ keyPath: KeyPath<Root, Value>, duration: Double = 0) {
        self.keyPath = keyPath
        self.duration = duration
    }
}

/// A timeline composed of keyframe tracks that drive continuous animations (`SwiftUI.KeyframeTimeline`).
public struct KeyframeTimeline<Value>: @unchecked Sendable {
    public var initialValue: Value
    public var duration: Double

    public init(initialValue: Value, duration: Double = 0) {
        self.initialValue = initialValue
        self.duration = duration
    }

    public func value(time: Double) -> Value {
        initialValue
    }
}
