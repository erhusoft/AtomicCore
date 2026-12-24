import Foundation
import AtomicGraph
import AtomicGraphics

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

    /// The shape of the effects of the pointer, which only touch screens draw.
    public static let hoverEffect = ContentShapeKinds(rawValue: 1 << 4)

    /// The shape of the ring around a view with the keyboard.
    public static let focusEffect = ContentShapeKinds(rawValue: 1 << 5)

    /// The shape that assistive technologies show.
    public static let accessibility = ContentShapeKinds(rawValue: 1 << 6)
}

/// A transition that animates changes to text or view content (`SwiftUI.ContentTransition`).
public struct ContentTransition: Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        case identity
        case opacity
        case interpolate
        case numericText(value: Double?, countsDown: Bool?)
        /// A symbol goes out as another comes in, at some speed.
        case symbolEffect(speed: Double)
    }

    let kind: Kind

    @_spi(Host) public static func _symbolEffect(speed: Double) -> ContentTransition {
        ContentTransition(kind: .symbolEffect(speed: speed))
    }

    public static let identity = ContentTransition(kind: .identity)
    public static let opacity = ContentTransition(kind: .opacity)
    public static let interpolate = ContentTransition(kind: .interpolate)

    public static func numericText(value: Double? = nil) -> ContentTransition {
        ContentTransition(kind: .numericText(value: value, countsDown: nil))
    }

    public static func numericText(countsDown: Bool) -> ContentTransition {
        ContentTransition(kind: .numericText(value: nil, countsDown: countsDown))
    }
}

/// The shape of the container (`SwiftUI.ContainerRelativeShape`); a rectangle, as when no container has given its own.
public struct ContainerRelativeShape: Shape, Equatable, Sendable {
    public init() {}

    public func path(in rect: LayoutRect) -> Path {
        Graph.noteRead()
        return ContainerShape.current?.path(in: rect) ?? Path(rect)
    }
}

nonisolated extension View {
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
        environment(\.contentTransition, transition)
    }
}

public struct _ContentShapeModifier: _RemoveGlobalActorIsolation, ViewModifier, Sendable {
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

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        wrapNode(&outputs, in: inputs) { child in
            let contentShape = modifier.value.value
            guard !contentShape.kind.intersection([.interaction, .hover]).isEmpty else { return child }
            let identity = UInt64(modifier.value.id.rawValue)
            let node = child.redrawing { frame in
                let items = child.items(in: frame).map { item in
                    guard case .hitRegion = item.content else { return item }
                    var shaped = item
                    shaped.contentHitShapes.append(ContentHitShape(modifier: contentShape, frame: frame, relativeTo: item.frame))
                    return shaped
                }
                guard contentShape.kind.contains(.interaction) else { return items }
                var shape = hitItem(HitRegion(id: identity, kind: .contentShape), frame: frame, identity: displayIdentity(identity))
                shape.contentHitShapes = [ContentHitShape(modifier: contentShape, frame: frame, relativeTo: frame.origin)]
                return inside(shape, items)
            }
            node.contentHitShapes.append(contentShape)
            return node
        }
        return outputs
    }
}

/// A shape in the region's coordinate space, so layout offsets move it with the region.
struct ContentHitShape {
    let kind: ContentShapeKinds
    let offset: LayoutPoint
    let evenOdd: Bool
    let path: AtomicGraphics.CGPath

    init(modifier: _ContentShapeModifier, frame: LayoutRect, relativeTo origin: LayoutPoint) {
        kind = modifier.kind
        offset = LayoutPoint(x: origin.x - frame.origin.x, y: origin.y - frame.origin.y)
        evenOdd = modifier.eoFill
        path = modifier.shape.path(in: LayoutRect(size: frame.size)).graphicsPath
    }

    func contains(_ point: LayoutPoint, for region: HitRegion.Kind) -> Bool {
        let relevant: ContentShapeKinds = region == .hover ? .hover : .interaction
        guard kind.contains(relevant) else { return true }
        return path.contains(AtomicGraphics.CGPoint(x: point.x + offset.x, y: point.y + offset.y),
                             evenOdd: evenOdd)
    }
}

/// Gives what is drawn inside a view the way its changes are shown, unless something further in gave it another.
func markContentTransition(
    _ outputs: inout _ViewOutputs, inputs: _ViewInputs, _ transition: @escaping () -> ContentTransition?
) {
    wrapNode(&outputs, in: inputs) { child in
        guard let transition = transition() else { return child }
        return child.redrawing { frame in
            child.items(in: frame).map { item in
                guard item.isDrawing, item.contentTransition == nil else { return item }
                var transitioned = item
                transitioned.contentTransition = transition
                return transitioned
            }
        }
    }
}

private struct ContentTransitionKey: EnvironmentKey { static let defaultValue = ContentTransition.identity }
private struct AddsDrawingGroupKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// How the changes of the content of the views are shown (`SwiftUI.EnvironmentValues.contentTransition`).
    public var contentTransition: ContentTransition {
        get { self[ContentTransitionKey.self] }
        set { self[ContentTransitionKey.self] = newValue }
    }

    /// Whether views that change their content are drawn apart for it. They already are here
    /// (`SwiftUI.EnvironmentValues.contentTransitionAddsDrawingGroup`).
    public var contentTransitionAddsDrawingGroup: Bool {
        get { self[AddsDrawingGroupKey.self] }
        set { self[AddsDrawingGroupKey.self] = newValue }
    }
}
