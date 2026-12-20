import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#elseif canImport(AtomicGraphics)
import AtomicGraphics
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
    enum PositionType: Hashable {
        case user
        case point(CGPoint)
        case edge(Edge)
        case id(AnyHashable)
    }

    let type: PositionType

    private init(type: PositionType) { self.type = type }

    public init(point: CGPoint) {
        self.type = .point(point)
    }

    public init(edge: Edge) {
        self.type = .edge(edge)
    }

    public init<ID: Hashable>(id: ID) {
        self.type = .id(AnyHashable(id))
    }

    public init() { self.init(edge: .top) }

    public var isPositionedByUser: Bool { type == .user }

    public var point: CGPoint? {
        if case .point(let point) = type { return point }
        return nil
    }

    public var edge: Edge? {
        if case .edge(let edge) = type { return edge }
        return nil
    }

    public func viewID<ID: Hashable>(type: ID.Type) -> ID? {
        if case .id(let id) = self.type { return id.base as? ID }
        return nil
    }

    public mutating func scrollTo(point: CGPoint) { self = ScrollPosition(point: point) }
    public mutating func scrollTo(edge: Edge) { self = ScrollPosition(edge: edge) }
    public mutating func scrollTo<ID: Hashable>(id: ID) { self = ScrollPosition(id: id) }

    static let positionedByUser = ScrollPosition(type: .user)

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

@_spi(Host) public struct _ScrollPositionRequest {
    let position: Binding<ScrollPosition>
    let anchor: UnitPoint?
}

@_spi(Host) public struct _ScrollGeometryObserver: @unchecked Sendable {
    let update: (ScrollGeometry) -> (() -> Void)?
    var affectsLayout = false
}

private struct ScrollPositionRequestKey: EnvironmentKey {
    static var defaultValue: _ScrollPositionRequest? { nil }
}

private struct ScrollGeometryObserversKey: EnvironmentKey {
    static let defaultValue: [_ScrollGeometryObserver] = []
}

extension EnvironmentValues {
    @_spi(Host) public var _scrollPositionRequest: _ScrollPositionRequest? {
        get { self[ScrollPositionRequestKey.self] }
        set { self[ScrollPositionRequestKey.self] = newValue }
    }

    @_spi(Host) public var _scrollGeometryObservers: [_ScrollGeometryObserver] {
        get { self[ScrollGeometryObserversKey.self] }
        set { self[ScrollGeometryObserversKey.self] = newValue }
    }
}

extension View {
    /// Calls the action when the transformed geometry value changes.
    public func onScrollGeometryChange<T: Equatable>(
        for type: T.Type,
        of transform: @escaping (ScrollGeometry) -> T,
        action: @escaping (T, T) -> Void
    ) -> some View {
        modifier(_ScrollGeometryModifier(transform: transform, action: action))
    }

    /// Reports the first viewport and each later change together with its content offset.
    @_spi(Host) public func _observeScrollViewport(_ action: @escaping (ScrollGeometry) -> Void) -> some View {
        modifier(_ScrollGeometryModifier(transform: { $0 }, action: { _, geometry in action(geometry) }, includeInitial: true))
    }

    /// Controls the programmatically driven scroll position of a scroll view.
    public func scrollPosition(_ position: Binding<ScrollPosition>, anchor: UnitPoint? = nil) -> some View {
        environment(\._scrollPositionRequest, _ScrollPositionRequest(position: position, anchor: anchor))
            .environment(\._marksScrollTargets, true)
    }
}

private final class PreviousScrollGeometry<Value> {
    var value: Value?
}

private struct _ScrollGeometryModifier<Value: Equatable>: ViewModifier {
    let transform: (ScrollGeometry) -> Value
    let action: (Value, Value) -> Void
    var includeInitial = false
    @State private var previous = PreviousScrollGeometry<Value>()

    func body(content: Content) -> some View {
        let previous = previous
        let observer = _ScrollGeometryObserver(update: { geometry in
            let value = transform(geometry)
            defer { previous.value = value }
            guard let old = previous.value ?? (includeInitial ? value : nil), previous.value != value else { return nil }
            return { action(old, value) }
        }, affectsLayout: includeInitial)
        return content.transformEnvironment(\._scrollGeometryObservers) { $0.append(observer) }
    }
}
