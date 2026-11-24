import Foundation
#if canImport(CoreGraphics)
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(WinCoreGraphics)
import WinCoreGraphics
#endif
#endif

// MARK: - _GestureInputs

/// An internal structure containing input data for gesture recognition passes.
public struct _GestureInputs: Equatable, Sendable {
    public var time: Double

    public init(time: Double = 0.0) {
        self.time = time
    }
}

// MARK: - _GestureOutputs

/// An internal structure containing output status from gesture recognition passes.
public struct _GestureOutputs: Equatable, Sendable {
    public var cancelled: Bool

    public init(cancelled: Bool = false) {
        self.cancelled = cancelled
    }
}

// MARK: - _DynamicPropertyBuffer

/// An internal buffer recording memory offsets of dynamic properties within view values.
public struct _DynamicPropertyBuffer: Equatable, Sendable {
    public var offsets: [Int]

    public init(offsets: [Int] = []) {
        self.offsets = offsets
    }

    public var count: Int {
        offsets.count
    }

    public mutating func append(offset: Int) {
        offsets.append(offset)
    }
}

// MARK: - _CALayerView

/// An internal view modifier rendering content via CoreAnimation or layer backend adaptors.
public struct _CALayerView: ViewModifier, Equatable, Sendable {
    public init() {}

    public func body(content: Content) -> some View {
        content
    }
}

// MARK: - _VisualEffectTransformOutputs

/// An internal output structure capturing transforms applied by visual effects.
public struct _VisualEffectTransformOutputs: Equatable, Sendable {
    public var scale: CGSize
    public var translation: CGSize

    public init(scale: CGSize = CGSize(width: 1.0, height: 1.0), translation: CGSize = .zero) {
        self.scale = scale
        self.translation = translation
    }
}

// MARK: - _ViewListCountInputs

/// An internal input descriptor specifying bounds for view list count evaluations.
public struct _ViewListCountInputs: Equatable, Sendable {
    public var maxCount: Int?

    public init(maxCount: Int? = nil) {
        self.maxCount = maxCount
    }
}

// MARK: - _TestApp

/// An internal test container simulating application entry points.
public struct _TestApp: Equatable, Sendable {
    public var name: String

    public init(name: String = "TestApp") {
        self.name = name
    }
}
