import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(WinCoreGraphics)
import WinCoreGraphics
#endif

/// The appearance of a material when its window or container is active or inactive (`SwiftUI.MaterialActiveAppearance`).
public struct MaterialActiveAppearance: Equatable, Hashable, Sendable {
    public enum Mode: Hashable, Sendable {
        case automatic
        case active
        case inactive
    }

    public let mode: Mode

    public init(mode: Mode) {
        self.mode = mode
    }

    public static let automatic = MaterialActiveAppearance(mode: .automatic)
    public static let active = MaterialActiveAppearance(mode: .active)
    public static let inactive = MaterialActiveAppearance(mode: .inactive)
}

/// A transition that moves a view from or toward a specific edge (`SwiftUI.MoveTransition`).
public struct MoveTransition: Equatable, Sendable {
    public var edge: Edge

    public init(edge: Edge) {
        self.edge = edge
    }
}

/// A keyframe that moves instantaneously to the target value at its scheduled time (`SwiftUI.MoveKeyframe`).
public struct MoveKeyframe<Value: Animatable>: @unchecked Sendable {
    public var toValue: Value

    public init(_ toValue: Value) {
        self.toValue = toValue
    }
}

/// A 2D mesh gradient defined by grid points and colors (`SwiftUI.MeshGradient`).
public struct MeshGradient: ShapeStyle, View, Sendable {
    public typealias Body = Never

    public var width: Int
    public var height: Int
    public var points: [SIMD2<Float>]
    public var colors: [Color]
    public var smoothsColors: Bool

    public init(
        width: Int,
        height: Int,
        points: [SIMD2<Float>],
        colors: [Color],
        smoothsColors: Bool = true
    ) {
        self.width = width
        self.height = height
        self.points = points
        self.colors = colors
        self.smoothsColors = smoothsColors
    }

    public var body: Never {
        fatalError("MeshGradient.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<Self>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        _ViewOutputs()
    }
}

extension EnvironmentValues {
    private struct MaterialActiveAppearanceKey: EnvironmentKey {
        static let defaultValue: MaterialActiveAppearance = .automatic
    }

    /// The material active appearance in the environment.
    public var materialActiveAppearance: MaterialActiveAppearance {
        get { self[MaterialActiveAppearanceKey.self] }
        set { self[MaterialActiveAppearanceKey.self] = newValue }
    }
}

extension View {
    /// Configures the active appearance of background materials for this view hierarchy.
    public func materialActiveAppearance(_ appearance: MaterialActiveAppearance) -> some View {
        environment(\.materialActiveAppearance, appearance)
    }
}
