import Foundation
import struct AtomicGraphics.CGSize

/// A proposed size for a view hierarchy (`SwiftUI.ProposedViewSize`).
public struct ProposedViewSize: Equatable, Hashable, Sendable {
    public var width: Double?
    public var height: Double?

    public init(width: Double?, height: Double?) {
        self.width = width
        self.height = height
    }

    public init(size: AtomicGraphics.CGSize.PlatformValue) {
        let size = AtomicGraphics.CGSize(platformValue: size)
        self.init(width: size.width, height: size.height)
    }

    public init(_ size: LayoutSize) {
        self.width = size.width
        self.height = size.height
    }

    public static let zero = ProposedViewSize(width: 0, height: 0)
    public static let infinity = ProposedViewSize(width: .infinity, height: .infinity)
    public static let unspecified = ProposedViewSize(width: nil, height: nil)
}

/// The corner radii for the four corners of a rectangle (`SwiftUI.RectangleCornerRadii`).
public struct RectangleCornerRadii: Equatable, Hashable, Sendable {
    public var topLeading: Double
    public var bottomLeading: Double
    public var bottomTrailing: Double
    public var topTrailing: Double

    public init(
        topLeading: Double = 0,
        bottomLeading: Double = 0,
        bottomTrailing: Double = 0,
        topTrailing: Double = 0
    ) {
        self.topLeading = topLeading
        self.bottomLeading = bottomLeading
        self.bottomTrailing = bottomTrailing
        self.topTrailing = topTrailing
    }
}

/// The corner insets for the four corners of a rectangle (`SwiftUI.RectangleCornerInsets`).
public struct RectangleCornerInsets: Equatable, Hashable, Sendable {
    public var topLeading: Double
    public var bottomLeading: Double
    public var bottomTrailing: Double
    public var topTrailing: Double

    public init(
        topLeading: Double = 0,
        bottomLeading: Double = 0,
        bottomTrailing: Double = 0,
        topTrailing: Double = 0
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
public struct PlaceholderContentView<V>: View {
    private let content: AnyView?

    public init() {
        content = nil
    }

    init(_ view: V) where V: View {
        content = AnyView(view)
    }

    init<Inner: View>(_ view: Inner, as type: V.Type) {
        content = AnyView(view)
    }

    public var body: some View {
        if let content { content }
    }
}
