import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(WinCoreGraphics)
import WinCoreGraphics
#endif

/// Geometric information describing a scrollable view (`SwiftUI.ScrollGeometry`).
public struct ScrollGeometry: Equatable, Sendable {
    public var contentOffset: CGPoint
    public var contentSize: CGSize
    public var contentInsets: EdgeInsets
    public var containerSize: CGSize

    public init(
        contentOffset: CGPoint = .zero,
        contentSize: CGSize = .zero,
        contentInsets: EdgeInsets = EdgeInsets(),
        containerSize: CGSize = .zero
    ) {
        self.contentOffset = contentOffset
        self.contentSize = contentSize
        self.contentInsets = contentInsets
        self.containerSize = containerSize
    }

    public var visibleRect: CGRect {
        CGRect(origin: contentOffset, size: containerSize)
    }

    public var bounds: CGRect {
        CGRect(origin: .zero, size: contentSize)
    }
}

/// A position that specifies where a scroll view is scrolled to (`SwiftUI.ScrollPosition`).
public struct ScrollPosition: Equatable, Hashable, @unchecked Sendable {
    private enum PositionType: Hashable {
        case topLeading
        case center
        case bottomTrailing
        case point(CGPoint)
        case edge(Edge)
        case id(AnyHashable)
    }

    private let type: PositionType

    public init(point: CGPoint) {
        self.type = .point(point)
    }

    public init(edge: Edge) {
        self.type = .edge(edge)
    }

    public init<ID: Hashable>(id: ID) {
        self.type = .id(AnyHashable(id))
    }

    public static let topLeading = ScrollPosition(edge: .top)
    public static let bottomTrailing = ScrollPosition(edge: .bottom)
}

/// A target location and velocity for scrolling (`SwiftUI.ScrollTarget`).
public struct ScrollTarget: Equatable, Sendable {
    public var rect: CGRect
    public var velocity: CGVector

    public init(rect: CGRect = .zero, velocity: CGVector = .zero) {
        self.rect = rect
        self.velocity = velocity
    }
}

/// A collection of sections within a container view (`SwiftUI.SectionCollection`).
public struct SectionCollection: Sendable {
    public var count: Int

    public init(count: Int = 0) {
        self.count = count
    }
}

/// Configuration values for rendering section content (`SwiftUI.SectionConfiguration`).
public struct SectionConfiguration: Sendable {
    public var isExpanded: Bool

    public init(isExpanded: Bool = true) {
        self.isExpanded = isExpanded
    }
}

extension View {
    /// Monitors geometric updates to the enclosing scroll view.
    public func onScrollGeometryChange<T: Equatable>(
        for type: T.Type,
        of transform: @escaping (ScrollGeometry) -> T,
        action: @escaping (T, T) -> Void
    ) -> some View {
        modifier(_ScrollGeometryModifier())
    }

    /// Controls the programmatically driven scroll position of a scroll view.
    public func scrollPosition(_ position: Binding<ScrollPosition>) -> some View {
        modifier(_ScrollPositionModifier(position: position))
    }
}

private struct _ScrollGeometryModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
    }
}

private struct _ScrollPositionModifier: ViewModifier {
    let position: Binding<ScrollPosition>

    func body(content: Content) -> some View {
        content
    }
}
