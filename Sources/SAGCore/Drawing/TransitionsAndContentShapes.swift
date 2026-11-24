import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(WinCoreGraphics)
import WinCoreGraphics
#endif

/// A composite transition with different insertion and removal behaviors (`SwiftUI.AsymmetricTransition`).
public struct AsymmetricTransition: Equatable, Sendable {
    public let insertion: AnyTransition
    public let removal: AnyTransition

    public init(insertion: AnyTransition, removal: AnyTransition) {
        self.insertion = insertion
        self.removal = removal
    }
}

/// The kinds of interaction tested for a content shape (`SwiftUI.ContentShapeKinds`).
public struct ContentShapeKinds: OptionSet, Sendable {
    public let rawValue: Int32

    public init(rawValue: Int32) {
        self.rawValue = rawValue
    }

    /// Interaction kind for hit testing / pointer clicks.
    public static let interaction = ContentShapeKinds(rawValue: 1 << 0)

    /// Interaction kind for drag and drop operations.
    public static let dragPreview = ContentShapeKinds(rawValue: 1 << 1)

    /// Interaction kind for context menu previews.
    public static let contextMenuPreview = ContentShapeKinds(rawValue: 1 << 2)

    /// Interaction kind for hover gestures.
    public static let hover = ContentShapeKinds(rawValue: 1 << 3)
}

/// A transition that animates changes to text or view content (`SwiftUI.ContentTransition`).
public struct ContentTransition: Hashable, Sendable {
    private enum Kind: Hashable, Sendable {
        case identity
        case opacity
        case interpolate
        case numericText(value: Double?)
    }

    private let kind: Kind

    public static let identity = ContentTransition(kind: .identity)
    public static let opacity = ContentTransition(kind: .opacity)
    public static let interpolate = ContentTransition(kind: .interpolate)

    public static func numericText(value: Double? = nil) -> ContentTransition {
        ContentTransition(kind: .numericText(value: value))
    }
}

/// A shape that adapts to the nearest container's corner radius (`SwiftUI.ContainerRelativeShape`).
public struct ContainerRelativeShape: Shape, Sendable {
    public init() {}

    public func path(in rect: LayoutRect) -> Path {
        RoundedRectangle(cornerRadius: 8).path(in: rect)
    }
}

extension View {
    /// Defines the shape of this view for hit-testing and pointer interactions.
    public func contentShape<S: Shape>(_ shape: S, eoFill: Bool = false) -> some View {
        modifier(_ContentShapeModifier(shape: AnyShape(shape), eoFill: eoFill, kind: .interaction))
    }

    /// Defines the shape of this view for specific interaction kinds.
    public func contentShape<S: Shape>(_ kind: ContentShapeKinds, _ shape: S, eoFill: Bool = false) -> some View {
        modifier(_ContentShapeModifier(shape: AnyShape(shape), eoFill: eoFill, kind: kind))
    }

    /// Applies a content transition to views with changing content.
    public func contentTransition(_ transition: ContentTransition) -> some View {
        modifier(_ContentTransitionModifier(transition: transition))
    }
}

public struct _ContentShapeModifier: ViewModifier, Sendable {
    public let shape: AnyShape
    public let eoFill: Bool
    public let kind: ContentShapeKinds

    public init(shape: AnyShape, eoFill: Bool, kind: ContentShapeKinds = .interaction) {
        self.shape = shape
        self.eoFill = eoFill
        self.kind = kind
    }

    public func body(content: Content) -> some View {
        content
    }
}

private struct _ContentTransitionModifier: ViewModifier {
    let transition: ContentTransition

    func body(content: Content) -> some View {
        content
    }
}
