/// The engine of a layout computer: a measuring function and the size cache that belongs to it [O, FASE7 §3: the cache
/// lives in the engine instance].
@_spi(Host) public final class LayoutEngineBox {
    private var measure: (ProposedLayoutSize) -> LayoutSize
    private let cache = ViewSizeCache()
    private let draw: ((LayoutRect) -> [DisplayListItem])?

    /// The layout priority of the node among its siblings in a stack.
    let priority: Double

    /// Every size measured by a node that draws. A stack probes each child with several proposals, so a cache of a few
    /// entries would be refilled at every level and the cost would grow exponentially with the depth of the tree.
    private var measured: [ProposedLayoutSize: LayoutSize] = [:]

    /// Where the space the node wants to its neighbours comes from.
    var spacingSource = NodeSpacingSource.unset {
        didSet { knownSpacing = nil }
    }
    private var knownSpacing: NodeSpacing?
    /// The space the node wants to its neighbours.
    var spacing: NodeSpacing {
        if let knownSpacing { return knownSpacing }
        let spacing: NodeSpacing = switch spacingSource {
        case .unset, .standard: NodeSpacing()
        case let .node(node, edges): edges == .all ? node.spacing : node.spacing.keeping(edges)
        case let .made(make): make()
        }
        knownSpacing = spacing
        return spacing
    }

    /// The cells of a grid row, so that the grid can place them in its columns.
    var gridCells: [LayoutEngineBox]?
    /// Where the node is drawn among its siblings, set by `zIndex`; `nil` keeps what the node inside it set.
    var zIndex: Double?
    /// How many grid columns the node takes, set by `gridCellColumns`; `nil` keeps what the node inside it set.
    var gridColumns: Int?
    /// A shape to apply to a region that wraps this node without changing its layout.
    var contentHitShapes: [_ContentShapeModifier] = []
    /// The order the node is drawn in among its siblings: higher is drawn later, over the others.
    var drawingOrder: Double { zIndex ?? 0 }
    /// The grid columns the node takes.
    var gridColumnSpan: Int { max(1, gridColumns ?? 1) }

    /// The alignment guides the node sets, computed from its dimensions.
    var alignmentGuides: [GuideKey: (ViewDimensions) -> Double] = [:]
    /// The guides that come from the children of a container, worked out when they are asked for.
    var mergedGuides: ((GuideKey, LayoutSize) -> Double?)?
    /// When `true` (e.g. frames and scroll viewports), standard geometric guides (`.leading`, `.center`, `.trailing`,
    /// `.top`, `.bottom`) are resolved from this node's own bounds rather than inherited from its child.
    var blocksStandardGuides = false
    /// The values the node gives the custom layout that places it, set by `layoutValue(key:value:)`.
    var layoutValues = LayoutValues()
    /// The layout container whose content this node arranges, if any.
    weak var arrangedBy: LayoutAdapter?
    /// What a custom layout arranges, so that content in several parts, such as a `ForEach` among other views, gives it
    /// all its views and not one for each part.
    var arrangedChildren: [LayoutEngineBox]?

    /// Keeps the traits `inner` set that this node, built around it, does not set itself. Alignment guides are kept as
    /// they are: a padding or a frame around the view does not move them.
    func inheritTraits(from inner: LayoutEngineBox) {
        guard inner !== self else { return }
        if zIndex == nil { zIndex = inner.zIndex }
        if case .unset = spacingSource { spacingSource = .node(inner, keeping: .all) }
        if gridColumns == nil { gridColumns = inner.gridColumns }
        if blocksStandardGuides {
            for (key, guide) in inner.alignmentGuides where !key.isStandardGeometric && alignmentGuides[key] == nil {
                alignmentGuides[key] = guide
            }
        } else {
            alignmentGuides.merge(inner.alignmentGuides) { own, _ in own }
        }
        if mergedGuides == nil { mergedGuides = inner.mergedGuides }
        layoutValues.merge(inner.layoutValues)
    }
    /// The vertical alignment a grid row asked for.
    var gridRowAlignment: VerticalAlignment?
    /// The rows of a grid being built in parts, such as a `ForEach` among other rows.
    var gridRows: [LayoutEngineBox]?
    /// Whether the node only puts its children in a line, as a `ForEach` does with its rows inside a stack.
    var isLine = false
    /// The rows of a lazy `ForEach` that the node stands for.
    var lazyRows: LazyRowSpan?
    /// The cells of a lazy grid being built in parts.
    var lazyCells: [LayoutEngineBox]?

    /// Creates an engine with the measuring function `measure`.
    @_spi(Host) public init(measure: @escaping (ProposedLayoutSize) -> LayoutSize) {
        self.measure = measure
        self.draw = nil
        self.priority = 0
    }

    /// Creates an engine that also draws the node inside the frame its parent gives it.
    init(
        priority: Double = 0,
        measure: @escaping (ProposedLayoutSize) -> LayoutSize,
        draw: @escaping (LayoutRect) -> [DisplayListItem]
    ) {
        self.measure = measure
        self.draw = draw
        self.priority = priority
    }

    /// What the node draws in `frame`, in the coordinates of the frame's parent. `frame` is the region the parent
    /// decided on after measuring; a node that does not fill it draws at its origin.
    func items(in frame: LayoutRect) -> [DisplayListItem] {
        draw?(frame) ?? []
    }

    /// The size for `proposal`, from the cache when the same proposal was measured before on this engine.
    @_spi(Host) public func size(_ proposal: ProposedLayoutSize) -> LayoutSize {
        guard draw != nil else {
            return cache.get(proposal) { measure(proposal) }
        }
        if let size = measured[proposal] {
            return size
        }
        let size = measure(proposal)
        measured[proposal] = size
        return size
    }

    /// Mutates the engine in place: the same instance, with a new measuring function, and an empty cache. A cached size
    /// is never served after the function changes, because a stale size is worse than one extra measurement.
    /// Apple's behaviour here is [?]; this is the conservative choice.
    @_spi(Host) public func replaceMeasure(_ newMeasure: @escaping (ProposedLayoutSize) -> LayoutSize) {
        measure = newMeasure
        cache.clear()
        measured.removeAll()
    }
}

/// What a node worked out the last time it was drawn. It is drawn again and again in the same size, somewhere else or
/// next to something that changed.
final class LastValue<Key: Equatable, Value> {
    private var last: (key: Key, value: Value)?

    func value(for key: Key, _ make: () -> Value) -> Value {
        if let last, last.key == key { return last.value }
        let value = make()
        last = (key, value)
        return value
    }
}
