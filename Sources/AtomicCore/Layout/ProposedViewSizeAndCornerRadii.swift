import Foundation
import struct AtomicGraphics.CGSize

/// The corner radii for the four corners of a rectangle (`SwiftUI.RectangleCornerRadii`).
public struct RectangleCornerRadii: Equatable, Hashable, Animatable, Sendable {
    public var topLeading: CGFloat
    public var bottomLeading: CGFloat
    public var bottomTrailing: CGFloat
    public var topTrailing: CGFloat

    public var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { .init(.init(topLeading, topTrailing), .init(bottomTrailing, bottomLeading)) }
        set {
            (topLeading, topTrailing) = (newValue.first.first, newValue.first.second)
            (bottomTrailing, bottomLeading) = (newValue.second.first, newValue.second.second)
        }
    }

    public init(
        topLeading: CGFloat = 0, bottomLeading: CGFloat = 0, bottomTrailing: CGFloat = 0, topTrailing: CGFloat = 0
    ) {
        self.topLeading = topLeading
        self.bottomLeading = bottomLeading
        self.bottomTrailing = bottomTrailing
        self.topTrailing = topTrailing
    }
}

/// The corner insets for the four corners of a rectangle (`SwiftUI.RectangleCornerInsets`).
public struct RectangleCornerInsets: Equatable, Hashable, Animatable, Sendable {
    public var topLeading: CGFloat
    public var bottomLeading: CGFloat
    public var bottomTrailing: CGFloat
    public var topTrailing: CGFloat

    public var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { .init(.init(topLeading, topTrailing), .init(bottomTrailing, bottomLeading)) }
        set {
            (topLeading, topTrailing) = (newValue.first.first, newValue.first.second)
            (bottomTrailing, bottomLeading) = (newValue.second.first, newValue.second.second)
        }
    }

    public init(
        topLeading: CGFloat = 0, bottomLeading: CGFloat = 0, bottomTrailing: CGFloat = 0, topTrailing: CGFloat = 0
    ) {
        self.topLeading = topLeading
        self.bottomLeading = bottomLeading
        self.bottomTrailing = bottomTrailing
        self.topTrailing = topTrailing
    }
}

/// A transition that pushes a view from a specific edge (`SwiftUI.PushTransition`).
public struct PushTransition: Equatable, Sendable {
    public var edge: Edge

    public init(edge: Edge) {
        self.edge = edge
    }
}

/// A placeholder view used when configuring container content (`SwiftUI.PlaceholderContentView`).
///
/// It shows the view it stands for when it was made with one, such as the view a `phaseAnimator(_:content:animation:)`
/// hands to its content, and nothing otherwise.
public struct PlaceholderContentView<V>: _RemoveGlobalActorIsolation, View {
    private let content: AnyView?

    public init() {
        content = nil
    }

    init(_ view: V) where V: View {
        content = AnyView(view)
    }

    /// Shows `view` in the place of the one it is for.
    nonisolated public init<Inner: View>(_ view: Inner, as type: V.Type) {
        content = AnyView(view)
    }

    public var body: some View {
        if let content { content }
    }
}
