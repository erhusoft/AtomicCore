import AtomicGraph
import Foundation

/// The appearance of a material when its window or container is active or inactive (`SwiftUI.MaterialActiveAppearance`).
public struct MaterialActiveAppearance: Equatable, Hashable, Sendable {
    public enum Mode: Hashable, Sendable {
        case automatic
        case active
        case inactive
        case matchWindow
    }

    public let mode: Mode

    public init(mode: Mode) {
        self.mode = mode
    }

    public static let automatic = MaterialActiveAppearance(mode: .automatic)
    public static let active = MaterialActiveAppearance(mode: .active)
    public static let inactive = MaterialActiveAppearance(mode: .inactive)
    /// Active when the window is.
    public static let matchWindow = MaterialActiveAppearance(mode: .matchWindow)
}

/// A transition that moves a view from or toward a specific edge (`SwiftUI.MoveTransition`).
public struct MoveTransition: Equatable, Sendable {
    public var edge: Edge

    public init(edge: Edge) {
        self.edge = edge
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

nonisolated extension View {
    /// Configures the active appearance of background materials for this view hierarchy.
    public func materialActiveAppearance(_ appearance: MaterialActiveAppearance) -> some View {
        environment(\.materialActiveAppearance, appearance)
    }
}
