import struct AtomicGraphics.CGPoint
import struct AtomicGraphics.CGRect
import struct AtomicGraphics.CGSize
import struct AtomicGraphics.CGVector
import AtomicGraphicsCompatibility

/// Geometric information describing a scrollable view (`SwiftUI.ScrollGeometry`).
public struct ScrollGeometry: Equatable, Sendable {
    @_spi(Host) public var graphicsContentOffset: AtomicGraphics.CGPoint
    @_spi(Host) public var graphicsContentSize: AtomicGraphics.CGSize
    @_spi(Host) public var graphicsContainerSize: AtomicGraphics.CGSize {
        didSet { visibleSize = nil }
    }
    /// What shows of the content with what is behind its insets, when the scroll view told it.
    var visibleSize: AtomicGraphics.CGSize?
    public var contentInsets: EdgeInsets

    public var contentOffset: AtomicGraphics.CGPoint.PlatformValue {
        get { graphicsContentOffset.platformValue }
        set { graphicsContentOffset = .init(platformValue: newValue) }
    }

    public var contentSize: AtomicGraphics.CGSize.PlatformValue {
        get { graphicsContentSize.platformValue }
        set { graphicsContentSize = .init(platformValue: newValue) }
    }

    public var containerSize: AtomicGraphics.CGSize.PlatformValue {
        get { graphicsContainerSize.platformValue }
        set { graphicsContainerSize = .init(platformValue: newValue) }
    }

    public init(
        contentOffset: AtomicGraphics.CGPoint.PlatformValue = .zero,
        contentSize: AtomicGraphics.CGSize.PlatformValue = .zero,
        contentInsets: EdgeInsets = EdgeInsets(),
        containerSize: AtomicGraphics.CGSize.PlatformValue = .zero
    ) {
        self.init(graphicsContentOffset: .init(platformValue: contentOffset),
                  graphicsContentSize: .init(platformValue: contentSize),
                  contentInsets: contentInsets,
                  graphicsContainerSize: .init(platformValue: containerSize))
    }

    init(
        graphicsContentOffset: AtomicGraphics.CGPoint,
        graphicsContentSize: AtomicGraphics.CGSize,
        contentInsets: EdgeInsets = EdgeInsets(),
        graphicsContainerSize: AtomicGraphics.CGSize
    ) {
        self.graphicsContentOffset = graphicsContentOffset
        self.graphicsContentSize = graphicsContentSize
        self.contentInsets = contentInsets
        self.graphicsContainerSize = graphicsContainerSize
    }

    public var visibleRect: AtomicGraphics.CGRect.PlatformValue {
        AtomicGraphics.CGRect(origin: graphicsContentOffset, size: visibleSize ?? graphicsContainerSize).platformValue
    }

    public var bounds: AtomicGraphics.CGRect.PlatformValue {
        AtomicGraphics.CGRect(origin: graphicsContentOffset, size: graphicsContainerSize).platformValue
    }
}

/// A position that specifies where a scroll view is scrolled to (`SwiftUI.ScrollPosition`).
public struct ScrollPosition: Equatable, Hashable, @unchecked Sendable {
    enum PositionType: Hashable {
        case user
        /// Where to go along each axis; the one that says nothing stays where it is.
        case point(x: CGFloat?, y: CGFloat?)
        case edge(Edge)
        case id(AnyHashable)
    }

    let type: PositionType

    private init(type: PositionType) { self.type = type }

    public init(point: AtomicGraphics.CGPoint.PlatformValue) {
        let point = AtomicGraphics.CGPoint(platformValue: point)
        self.type = .point(x: Double(point.x), y: Double(point.y))
    }

    public init(edge: Edge) {
        self.type = .edge(edge)
    }

    public init<ID: Hashable>(id: ID) {
        self.type = .id(AnyHashable(id))
    }

    public init() { self.init(edge: .top) }

    public var isPositionedByUser: Bool { type == .user }

    public var point: AtomicGraphics.CGPoint.PlatformValue? {
        if case .point(let x?, let y?) = type { return AtomicGraphics.CGPoint(x: x, y: y).platformValue }
        return nil
    }

    /// Where it is along the horizontal axis, when it was sent there.
    public var x: CGFloat? {
        if case .point(let x, _) = type { return x }
        return nil
    }

    /// Where it is along the vertical axis, when it was sent there.
    public var y: CGFloat? {
        if case .point(_, let y) = type { return y }
        return nil
    }

    /// The identity of the view it was sent to, whatever its type.
    public var viewID: (any Hashable & Sendable)? {
        guard case .id(let id) = type else { return nil }
        // They only differ for the compiler.
        return (id.base as? any Hashable).map { unsafeBitCast($0, to: (any Hashable & Sendable).self) }
    }

    /// The point of the view that lines up with the same point of the scroll view, when it was sent to a view.
    public internal(set) var anchor: UnitPoint?

    /// A position on a view, with the point of it that lines up (`SwiftUI.ScrollPosition.init(id:anchor:)`).
    @_disfavoredOverload
    public init(id: some Hashable & Sendable, anchor: UnitPoint? = nil) {
        self.type = .id(AnyHashable(id))
        self.anchor = anchor
    }

    /// A position that will tell which view of that type of identity is at the start
    /// (`SwiftUI.ScrollPosition.init(idType:)`).
    public init(idType: (some Hashable & Sendable).Type) { self.init() }

    public init(idType: (some Hashable & Sendable).Type, edge: Edge) { self.init(edge: edge) }

    public init(idType: (some Hashable & Sendable).Type, point: AtomicGraphics.CGPoint.PlatformValue) { self.init(point: point) }

    public init(idType: (some Hashable & Sendable).Type = Never.self, x: Double, y: Double) { self.type = .point(x: x, y: y) }

    public init(idType: (some Hashable & Sendable).Type = Never.self, x: Double) { self.type = .point(x: x, y: nil) }

    public init(idType: (some Hashable & Sendable).Type = Never.self, y: Double) { self.type = .point(x: nil, y: y) }

    @_disfavoredOverload
    public mutating func scrollTo(id: some Hashable & Sendable, anchor: UnitPoint? = nil) {
        self = ScrollPosition(id: id, anchor: anchor)
    }

    public mutating func scrollTo(x: Double, y: Double) { self = ScrollPosition(x: x, y: y) }
    public mutating func scrollTo(x: Double) { self = ScrollPosition(x: x) }
    public mutating func scrollTo(y: Double) { self = ScrollPosition(y: y) }

    public var edge: Edge? {
        if case .edge(let edge) = type { return edge }
        return nil
    }

    public func viewID<ID: Hashable>(type: ID.Type) -> ID? {
        if case .id(let id) = self.type { return id.base as? ID }
        return nil
    }

    public mutating func scrollTo(point: AtomicGraphics.CGPoint.PlatformValue) { self = ScrollPosition(point: point) }
    public mutating func scrollTo(edge: Edge) { self = ScrollPosition(edge: edge) }
    public mutating func scrollTo<ID: Hashable>(id: ID) { self = ScrollPosition(id: id) }

    static let positionedByUser = ScrollPosition(type: .user)

    public static let topLeading = ScrollPosition(edge: .top)
    public static let bottomTrailing = ScrollPosition(edge: .bottom)
}

/// A target location and velocity for scrolling (`SwiftUI.ScrollTarget`).
public struct ScrollTarget: Equatable, Sendable {
    @_spi(Host) public var graphicsRect: AtomicGraphics.CGRect
    @_spi(Host) public var graphicsVelocity: AtomicGraphics.CGVector

    public var rect: AtomicGraphics.CGRect.PlatformValue {
        get { graphicsRect.platformValue }
        set { graphicsRect = .init(platformValue: newValue) }
    }

    public var velocity: AtomicGraphics.CGVector.PlatformValue {
        get { graphicsVelocity.platformValue }
        set { graphicsVelocity = .init(platformValue: newValue) }
    }

    public init(rect: AtomicGraphics.CGRect.PlatformValue = .zero,
                velocity: AtomicGraphics.CGVector.PlatformValue = .zero) {
        self.init(graphicsRect: .init(platformValue: rect), graphicsVelocity: .init(platformValue: velocity))
    }

    @_spi(Host) public init(graphicsRect: AtomicGraphics.CGRect, graphicsVelocity: AtomicGraphics.CGVector = .zero) {
        self.graphicsRect = graphicsRect
        self.graphicsVelocity = graphicsVelocity
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        // Platform rectangle equality can treat different signed sizes as the same rectangle.
        lhs.rect == rhs.rect && lhs.graphicsVelocity == rhs.graphicsVelocity
    }
}

@_spi(Host) public struct _ScrollPositionRequest {
    let position: Binding<ScrollPosition>
    let anchor: UnitPoint?
    /// Hears the identifier of the view that is at the anchor, when it is asked for.
    var idShown: ((AnyHashable) -> Void)?

    init(position: Binding<ScrollPosition>, anchor: UnitPoint?, idShown: ((AnyHashable) -> Void)? = nil) {
        self.position = position
        self.anchor = anchor
        self.idShown = idShown
    }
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

nonisolated extension View {
    /// Calls the action with the value `transform` makes of the geometry of the scroll view, twice the same one at first,
    /// and each time the value changes (`SwiftUI.View.onScrollGeometryChange(for:of:action:)`).
    public func onScrollGeometryChange<T: Equatable>(
        for type: T.Type,
        of transform: @escaping (ScrollGeometry) -> T,
        action: @escaping (T, T) -> Void
    ) -> some View {
        modifier(_ScrollGeometryModifier(transform: transform, action: action))
    }

    /// Reports the first viewport and each later change together with its content offset.
    @_spi(Host) public func _observeScrollViewport(_ action: @escaping (ScrollGeometry) -> Void) -> some View {
        modifier(_ScrollGeometryModifier(transform: { $0 }, action: { _, geometry in action(geometry) }, affectsLayout: true))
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

private struct _ScrollGeometryModifier<Value: Equatable>: _RemoveGlobalActorIsolation, ViewModifier {
    let transform: (ScrollGeometry) -> Value
    let action: (Value, Value) -> Void
    var affectsLayout = false
    @State private var previous = PreviousScrollGeometry<Value>()

    func body(content: Content) -> some View {
        let previous = previous
        let observer = _ScrollGeometryObserver(update: { geometry in
            let value = transform(geometry)
            defer { previous.value = value }
            guard previous.value != value else { return nil }
            let old = previous.value ?? value
            return { action(old, value) }
        }, affectsLayout: affectsLayout)
        return content.transformEnvironment(\._scrollGeometryObservers) { $0.append(observer) }
    }
}
