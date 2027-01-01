import AtomicGraph

/// The engine of a layout computer: a measuring function and the size cache that belongs to it [O, FASE7 §3: the cache
/// lives in the engine instance].
@_spi(Host) public final class LayoutEngineBox {
    private var measure: (ProposedLayoutSize) -> LayoutSize
    private lazy var cache = ViewSizeCache()
    private var draw: ((LayoutRect) -> [DisplayListItem])?

    /// The layout priority of the node among its siblings in a stack. What changes the size of a view, as a padding or a
    /// frame do, does not have the one of the view.
    let priority: Double

    /// Every size measured by a node that draws. A stack probes each child with several proposals, so a cache of a few
    /// entries would be refilled at every level and the cost would grow exponentially with the depth of the tree.
    private var measured = MeasuredSizes()

    /// What it drew the last time.
    private var drawn: Drawing?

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

    /// Whether there is no view here, as with an optional one that is `nil`. One that takes nothing is a view all the
    /// same, with its place among others.
    private(set) var isNothing = false

    /// The node where there is no view.
    /// - Parameter notes: What is still told of it, as the changes that an `onChange` sees.
    static func nothing(noting notes: [DisplayListItem] = []) -> LayoutEngineBox {
        let node = LayoutEngineBox { _ in LayoutSize(width: 0, height: 0) }
        node.isNothing = true
        node.spacingSource = .made { .zero }
        if !notes.isEmpty { node.notes = notes }
        return node
    }

    /// Items that go with those the node draws and take no room: those of the views that are not there.
    var notes: [DisplayListItem] {
        get { rare?.notes ?? [] }
        set { setRare(\.notes, newValue) }
    }

    /// What only a few nodes have.
    private final class Rare {
        var notes: [DisplayListItem] = []
        var gridCells: [LayoutEngineBox]?
        var gridColumns: Int?
        var gridRowAlignment: VerticalAlignment?
        var gridRows: [LayoutEngineBox]?
        var contentHitShapes: [_ContentShapeModifier] = []
        weak var arrangedBy: AnyObject?
        var arrangedChildren: [LayoutEngineBox]?
        var lazyRows: LazyRowSpan?
        var lazyCells: [LayoutEngineBox]?
        var layoutValues = LayoutValues()
        var containerValues: ContainerValues?
        var section: Int?
        var sectionPart: SectionPart?
    }
    private var rare: Rare?

    private func setRare<Value>(_ path: ReferenceWritableKeyPath<Rare, Value>, _ value: Value) {
        let rare = rare ?? Rare()
        self.rare = rare
        rare[keyPath: path] = value
    }

    /// The cells of a grid row, so that the grid can place them in its columns.
    var gridCells: [LayoutEngineBox]? {
        get { rare?.gridCells }
        set { setRare(\.gridCells, newValue) }
    }
    /// Where the node is drawn among its siblings, set by `zIndex`; `nil` keeps what the node inside it set.
    var zIndex: Double?
    /// How many grid columns the node takes, set by `gridCellColumns`; `nil` keeps what the node inside it set.
    var gridColumns: Int? {
        get { rare?.gridColumns }
        set { setRare(\.gridColumns, newValue) }
    }
    /// A shape to apply to a region that wraps this node without changing its layout.
    var contentHitShapes: [_ContentShapeModifier] {
        get { rare?.contentHitShapes ?? [] }
        set { setRare(\.contentHitShapes, newValue) }
    }
    /// The order the node is drawn in among its siblings: higher is drawn later, over the others.
    var drawingOrder: Double { zIndex ?? 0 }
    /// The grid columns the node takes. With none, it is where the next cell is, and does not push it along.
    var gridColumnSpan: Int { max(0, gridColumns ?? 1) }

    /// The alignment guides the node sets, computed from its dimensions.
    var alignmentGuides: [GuideKey: (ViewDimensions) -> CGFloat] = [:]
    /// The guides that come from the children of a container, worked out when they are asked for.
    var mergedGuides: ((GuideKey, LayoutSize) -> Double?)?
    /// When `true` (e.g. frames and scroll viewports), standard geometric guides (`.leading`, `.center`, `.trailing`,
    /// `.top`, `.bottom`) are resolved from this node's own bounds rather than inherited from its child.
    var blocksStandardGuides = false
    /// The values the node gives the custom layout that places it, set by `layoutValue(key:value:)`.
    var layoutValues: LayoutValues {
        get { rare?.layoutValues ?? LayoutValues() }
        set { setRare(\.layoutValues, newValue) }
    }
    /// The values the node gives the container that places it, set by `containerValue(_:_:)`.
    var containerValues: ContainerValues? {
        get { rare?.containerValues }
        set { setRare(\.containerValues, newValue) }
    }
    /// The layout container whose content this node arranges, if any.
    var arrangedBy: AnyObject? {
        get { rare?.arrangedBy }
        set { setRare(\.arrangedBy, newValue) }
    }
    /// What a custom layout arranges, so that content in several parts, such as a `ForEach` among other views, gives it
    /// all its views and not one for each part.
    var arrangedChildren: [LayoutEngineBox]? {
        get { rare?.arrangedChildren }
        set { setRare(\.arrangedChildren, newValue) }
    }

    /// Keeps the traits `inner` set that this node, built around it, does not set itself. Alignment guides are kept as
    /// they are: a padding or a frame around the view does not move them.
    /// - Parameter isContainer: Whether this is a container, and what the view says to the one it is in stays there.
    func inheritTraits(from inner: LayoutEngineBox, isContainer: Bool = false) {
        guard inner !== self else { return }
        if case .unset = spacingSource { spacingSource = .node(inner, keeping: .all) }
        if blocksStandardGuides {
            for (key, guide) in inner.alignmentGuides where !key.isStandardGeometric && alignmentGuides[key] == nil {
                alignmentGuides[key] = guide
            }
        } else if alignmentGuides.isEmpty {
            alignmentGuides = inner.alignmentGuides
        } else if !inner.alignmentGuides.isEmpty {
            alignmentGuides.merge(inner.alignmentGuides) { own, _ in own }
        }
        if mergedGuides == nil { mergedGuides = inner.mergedGuides }
        guard !isContainer else { return }
        if zIndex == nil { zIndex = inner.zIndex }
        if let columns = inner.gridColumns, gridColumns == nil { gridColumns = columns }
        if let values = inner.rare?.layoutValues, !values.isEmpty { layoutValues.merge(values) }
        inheritMarks(from: inner)
        if let values = inner.rare?.containerValues { containerValues = containerValues?.merging(values) ?? values }
    }

    /// Takes what is known of the place of `inner` in its section.
    func inheritMarks(from inner: LayoutEngineBox) {
        if let section = inner.section, self.section == nil { self.section = section }
        if let part = inner.sectionPart, sectionPart == nil { sectionPart = part }
    }

    /// The vertical alignment a grid row asked for.
    var gridRowAlignment: VerticalAlignment? {
        get { rare?.gridRowAlignment }
        set { setRare(\.gridRowAlignment, newValue) }
    }
    /// The rows of a grid being built in parts, such as a `ForEach` among other rows.
    var gridRows: [LayoutEngineBox]? {
        get { rare?.gridRows }
        set { setRare(\.gridRows, newValue) }
    }
    /// The views of a container that the node stands for, or all of them.
    var parts: ContainerParts?
    /// Whether the node only puts its children in a line, as a `ForEach` does with its rows inside a stack.
    var isLine: Bool { parts?.isLine ?? false }
    /// The first view of a line, those of the lines inside it included.
    var firstInLine: LayoutEngineBox? { parts?.first }
    /// The rows of a lazy `ForEach` that the node stands for.
    var lazyRows: LazyRowSpan? {
        get { rare?.lazyRows }
        set { setRare(\.lazyRows, newValue) }
    }
    /// The section the node is in, for a lazy container, which tells it from the others next to it.
    var section: Int? {
        get { rare?.section }
        set { setRare(\.section, newValue) }
    }
    /// Which part of its section the node is; `nil` for its content.
    var sectionPart: SectionPart? {
        get { rare?.sectionPart }
        set { setRare(\.sectionPart, newValue) }
    }
    /// The cells of a lazy grid being built in parts.
    var lazyCells: [LayoutEngineBox]? {
        get { rare?.lazyCells }
        set { setRare(\.lazyCells, newValue) }
    }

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

    /// Creates an engine that places what is inside it for the proposal its size came from, as SwiftUI does: a stack that
    /// shared out only what it took would give its views other sizes than the ones it was measured with.
    convenience init(
        priority: Double = 0,
        measure: @escaping (ProposedLayoutSize) -> LayoutSize,
        place: @escaping (LayoutRect, ProposedLayoutSize) -> [DisplayListItem]
    ) {
        self.init(priority: priority, measure: measure, draw: { _ in [] })
        draw = { [unowned self] frame in place(frame, proposal(for: frame.size)) }
    }

    /// The last proposal the node answered with `size`, or `size` itself.
    func proposal(for size: LayoutSize) -> ProposedLayoutSize {
        measured.proposal(for: size) ?? ProposedLayoutSize(size)
    }

    /// Marks the currently-caching ancestor `LayoutEngineBox` as dependent on its absolute origin so its cached
    /// items are rebuilt instead of translated when moved.
    static func markDependsOnOrigin() {
        Kept.originTracker?.dependsOnOrigin = true
    }

    /// What the node draws in `frame`, in the coordinates of the frame's parent. `frame` is the region the parent
    /// decided on after measuring; a node that does not fill it draws at its origin.
    ///
    /// What it draws twice in the same place is kept for the next times: most of a window stays as it was when something
    /// changes, or is only moved or faded by what is around it. The node is another one when what it shows changes.
    func items(in frame: LayoutRect) -> [DisplayListItem] {
        guard let reads = Graph.readCount else { return drawing(in: frame) }
        if let last = drawn, !last.follows {
            let around = Kept.Around(proposal: proposal(for: frame.size))
            if last.frame == frame {
                if let kept = last.kept, kept.around == around {
                    return kept.items
                }
                guard !Kept.isKeeping else { return drawing(in: frame) }
                let tracker = Kept.OriginTracker()
                let items = Kept.$isKeeping.withValue(true) {
                    Kept.$originTracker.withValue(tracker) { drawing(in: frame) }
                }
                let follows = Graph.readCount != reads
                drawn = Drawing(
                    frame: frame,
                    follows: follows,
                    kept: follows ? nil : Kept(items, around: around, dependsOnOrigin: tracker.dependsOnOrigin)
                )
                return items
            } else if let kept = last.kept, !kept.dependsOnOrigin,
                      last.frame.size == frame.size, kept.around == around {
                let dx = frame.origin.x - last.frame.origin.x
                let dy = frame.origin.y - last.frame.origin.y
                var shifted = kept.items
                for index in shifted.indices {
                    shifted[index].frame.x += dx
                    shifted[index].frame.y += dy
                }
                drawn = Drawing(
                    frame: frame,
                    follows: false,
                    kept: Kept(shifted, around: around, dependsOnOrigin: false)
                )
                return shifted
            }
        }
        let items = drawing(in: frame)
        drawn = Drawing(frame: frame, follows: Graph.readCount != reads)
        return items
    }

    private func drawing(in frame: LayoutRect) -> [DisplayListItem] {
        let items = draw?(frame) ?? []
        guard let notes = rare?.notes, !notes.isEmpty else { return items }
        return items + notes
    }

    /// Where a node drew the last time.
    private struct Drawing {
        let frame: LayoutRect
        /// Whether it depends on something that the node does not have, and would miss its changes.
        let follows: Bool
        var kept: Kept?
    }

    /// What a node draws, and what it depends on besides the node and its place.
    private final class Kept {
        struct Around: Equatable {
            let proposal: ProposedLayoutSize
            let spaces = DrawingCoordinateSpaces.current
            let region = SafeArea.region
        }

        final class OriginTracker: @unchecked Sendable {
            var dependsOnOrigin = false
        }

        /// Whether a node around keeps all that is drawn.
        @TaskLocal static var isKeeping = false
        @TaskLocal static var originTracker: OriginTracker?

        let items: [DisplayListItem]
        let around: Around
        let dependsOnOrigin: Bool

        init(_ items: [DisplayListItem], around: Around, dependsOnOrigin: Bool) {
            self.items = items
            self.around = around
            self.dependsOnOrigin = dependsOnOrigin
        }
    }

    /// The size for `proposal`, from the cache when the same proposal was measured before on this engine.
    @_spi(Host) public func size(_ proposal: ProposedLayoutSize) -> LayoutSize {
        guard draw != nil else {
            return cache.get(proposal) { measure(proposal) }
        }
        if let size = measured.size(for: proposal) {
            return size
        }
        let size = measure(proposal)
        measured.add(size, for: proposal)
        return size
    }

    /// Mutates the engine in place: the same instance, with a new measuring function, and an empty cache. A cached size
    /// is never served after the function changes, because a stale size is worse than one extra measurement.
    /// Apple's behaviour here is [?]; this is the conservative choice.
    @_spi(Host) public func replaceMeasure(_ newMeasure: @escaping (ProposedLayoutSize) -> LayoutSize) {
        measure = newMeasure
        cache.clear()
        measured = MeasuredSizes()
        drawn = nil
    }
}

/// The sizes a node was measured with, the last ones.
private struct MeasuredSizes {
    private var entries: [(proposal: ProposedLayoutSize, size: LayoutSize, asked: Int)] = []
    private var next = 0
    /// How many times a size was asked for.
    private var count = 0
    /// A stack probes each child with a few proposals. More than these come one after another, as while a window is
    /// resized, and looking through them would cost more than measuring.
    private static let limit = 12

    mutating func size(for proposal: ProposedLayoutSize) -> LayoutSize? {
        for index in entries.indices where entries[index].proposal == proposal {
            count += 1
            entries[index].asked = count
            return entries[index].size
        }
        return nil
    }

    /// The last proposal that was answered with `size`, but for what is lost in adding and taking away insets.
    func proposal(for size: LayoutSize) -> ProposedLayoutSize? {
        var last: (proposal: ProposedLayoutSize, asked: Int)?
        for entry in entries where entry.asked > last?.asked ?? 0 {
            guard abs(entry.size.width - size.width) < 0.001, abs(entry.size.height - size.height) < 0.001 else { continue }
            last = (entry.proposal, entry.asked)
        }
        return last?.proposal
    }

    mutating func add(_ size: LayoutSize, for proposal: ProposedLayoutSize) {
        count += 1
        if entries.count < Self.limit {
            entries.append((proposal, size, count))
        } else {
            entries[next] = (proposal, size, count)
            next = (next + 1) % Self.limit
        }
    }
}

/// The views that several parts of the content of a container give it, such as a `ForEach` among other views. The
/// container takes them one by one, as if all of them were written there.
struct ContainerParts {
    /// Tells the container from any other, or 0 when nobody else takes its views.
    let container: Int
    /// Tells the container whose views these are, though it may take them as they come, as the lazy ones do. A modifier
    /// around the node goes around each of them.
    var modified = 0
    let views: [LayoutEngineBox]
    var isLine = false
    /// The node of some other views in the same place.
    let arranging: ([LayoutEngineBox]) -> LayoutEngineBox

    /// The first view, those of the lines inside it included.
    var first: LayoutEngineBox? {
        guard isLine, let first = views.first(where: { !$0.isNothing }) else { return nil }
        return first.firstInLine ?? first
    }

    /// The views that `children` stand for in `container`.
    static func views(of children: [LayoutEngineBox], in container: Int) -> [LayoutEngineBox] {
        guard container != 0, children.contains(where: { $0.parts?.container == container }) else { return children }
        return children.flatMap { child -> [LayoutEngineBox] in
            if let parts = child.parts, parts.container == container { parts.views } else { [child] }
        }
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

/// Nodes, told apart by which ones they are: a container made of the same nodes is the same one, and the key keeps them,
/// so that none of them is taken for a later node in its place.
struct SameNodes: Equatable {
    let nodes: [LayoutEngineBox]
    /// How the container places them, as it reads it now.
    var reading: StackArrangement.Reading?

    static func == (lhs: SameNodes, rhs: SameNodes) -> Bool {
        lhs.reading == rhs.reading && lhs.nodes.count == rhs.nodes.count && zip(lhs.nodes, rhs.nodes).allSatisfy { $0 === $1 }
    }
}
