import AtomicGraph

/// The views a layout measures and places (`SwiftUI.LayoutSubviews`).
public struct LayoutSubviews: RandomAccessCollection, Equatable, @unchecked Sendable {
    public typealias Element = LayoutSubview
    public typealias Index = Int
    public typealias SubSequence = LayoutSubviews

    /// The direction of the container. Layouts work from left to right: the container turns around what they place.
    public var layoutDirection: LayoutDirection
    private let subviews: [LayoutSubview]

    @_spi(Host) public init(subviews: [LayoutSubview], layoutDirection: LayoutDirection = .leftToRight) {
        self.subviews = subviews
        self.layoutDirection = layoutDirection
    }

    public var startIndex: Int { 0 }
    public var endIndex: Int { subviews.count }
    public subscript(position: Int) -> LayoutSubview { subviews[position] }

    /// Some of the subviews. Their positions start from zero again.
    public subscript(bounds: Range<Int>) -> LayoutSubviews {
        LayoutSubviews(subviews: Array(subviews[bounds]), layoutDirection: layoutDirection)
    }

    /// The subviews at some positions, in that order.
    public subscript<S: Sequence>(indices: S) -> LayoutSubviews where S.Element == Int {
        LayoutSubviews(subviews: indices.map { subviews[$0] }, layoutDirection: layoutDirection)
    }
}

/// Where a custom layout placed its subviews while it was placing them.
final class LayoutPlacements {
    var rects: [Int: LayoutRect] = [:]
}

/// A subview proxy provided to a custom layout container (`SwiftUI.LayoutSubview`).
public struct LayoutSubview: @unchecked Sendable {
    let engine: LayoutEngineBox
    private let index: Int
    private let placements: LayoutPlacements?

    @_spi(Host) public init(engine: LayoutEngineBox) {
        self.init(engine: engine, index: 0, placements: nil)
    }

    init(engine: LayoutEngineBox, index: Int, placements: LayoutPlacements?) {
        self.engine = engine
        self.index = index
        self.placements = placements
    }

    /// Measures the subview in the given proposed size.
    public func sizeThatFits(_ proposal: ProposedLayoutSize) -> LayoutSize {
        engine.size(proposal)
    }

    /// The subview's size for `proposal`, with the alignment guides it sets.
    public func dimensions(in proposal: ProposedLayoutSize) -> ViewDimensions {
        engine.dimensions(engine.size(proposal))
    }

    /// The layout priority of the subview, set with `layoutPriority(_:)`.
    public var priority: Double { engine.priority }

    /// The space the subview wants around it.
    public var spacing: ViewSpacing { ViewSpacing(engine.spacing) }

    /// The values the subview sets with `containerValue(_:_:)`.
    public var containerValues: ContainerValues { engine.containerValues ?? ContainerValues() }

    /// The value the subview sets for `key` with `layoutValue(key:value:)`.
    public subscript<K: LayoutValueKey>(key: K.Type) -> K.Value {
        engine.layoutValues[key]
    }

    /// Places the subview with its `anchor` at `position`, at the size it takes for `proposal`. Only valid while the
    /// layout places its subviews.
    public func place(at position: LayoutPoint, anchor: UnitPoint = .topLeading, proposal: ProposedLayoutSize) {
        let size = engine.size(proposal)
        placements?.rects[index] = LayoutRect(x: position.x - anchor.x * size.width,
                                              y: position.y - anchor.y * size.height,
                                              width: size.width, height: size.height)
    }
}

extension LayoutSubview: Equatable {
    public static func == (lhs: LayoutSubview, rhs: LayoutSubview) -> Bool {
        lhs.engine === rhs.engine
    }
}

/// A type that defines the geometry of a collection of views (`SwiftUI.Layout`).
public protocol Layout: Animatable, Sendable {
    /// Cache storage used by the layout algorithm.
    associatedtype Cache = Void
    typealias Subviews = LayoutSubviews

    /// What the layout is like for the views in it, such as the way a divider goes.
    static var layoutProperties: LayoutProperties { get }

    /// Creates and initializes a cache for a layout instance.
    func makeCache(subviews: LayoutSubviews) -> Self.Cache

    /// Updates the cache when the subviews change.
    func updateCache(_ cache: inout Self.Cache, subviews: LayoutSubviews)

    /// Returns the size of the container view that fits the proposed size.
    func sizeThatFits(
        proposal: ProposedLayoutSize,
        subviews: LayoutSubviews,
        cache: inout Self.Cache
    ) -> LayoutSize

    /// Assigns positions and sizes to the subviews.
    func placeSubviews(
        in bounds: LayoutRect,
        proposal: ProposedLayoutSize,
        subviews: LayoutSubviews,
        cache: inout Self.Cache
    )

    /// The space the container wants around it.
    func spacing(subviews: LayoutSubviews, cache: inout Self.Cache) -> ViewSpacing

    /// Where the container's horizontal guide is.
    func explicitAlignment(of guide: HorizontalAlignment, in bounds: LayoutRect, proposal: ProposedLayoutSize,
                           subviews: LayoutSubviews, cache: inout Self.Cache) -> CGFloat?

    /// Where the container's vertical guide is.
    func explicitAlignment(of guide: VerticalAlignment, in bounds: LayoutRect, proposal: ProposedLayoutSize,
                           subviews: LayoutSubviews, cache: inout Self.Cache) -> CGFloat?
}

extension Layout {
    public static var layoutProperties: LayoutProperties { LayoutProperties() }

    /// The subviews changed: the cache is made again.
    public func updateCache(_ cache: inout Self.Cache, subviews: LayoutSubviews) { cache = makeCache(subviews: subviews) }

    /// The space the container wants around it: what its subviews want, together.
    public func spacing(subviews: LayoutSubviews, cache: inout Self.Cache) -> ViewSpacing {
        subviews.reduce(ViewSpacing()) { $0.union($1.spacing) }
    }

    /// Where the container's guide is; `nil` leaves it where the guides of its subviews are.
    public func explicitAlignment(of guide: HorizontalAlignment, in bounds: LayoutRect, proposal: ProposedLayoutSize,
                                  subviews: LayoutSubviews, cache: inout Self.Cache) -> CGFloat? {
        nil
    }

    /// Where the container's guide is; `nil` leaves it where the guides of its subviews are.
    public func explicitAlignment(of guide: VerticalAlignment, in bounds: LayoutRect, proposal: ProposedLayoutSize,
                                  subviews: LayoutSubviews, cache: inout Self.Cache) -> CGFloat? {
        nil
    }
}

extension Layout where Cache == Void {
    public func makeCache(subviews: LayoutSubviews) -> Void { () }
}

extension Layout {
    /// Calls the layout as a function to produce a layout-driven container view.
    public func callAsFunction<Content: View>(@ViewBuilder _ content: () -> Content) -> LayoutContainer<Self, Content> {
        LayoutContainer(layout: self, content: content())
    }
}

/// A view container that arranges its content using a custom `Layout`.
public struct LayoutContainer<L: Layout, Content: View>: _RemoveGlobalActorIsolation, View {
    public typealias Body = Never

    public let layout: L
    public let content: Content

    public init(layout: L, content: Content) {
        self.layout = layout
        self.content = content
    }

    public var body: Never {
        fatalError("LayoutContainer.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<LayoutContainer<L, Content>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let container = view.value
        let environment = inputs.base.environment
        let layout = L.AnimatableData.self == EmptyAnimatableData.self ? nil
            : animated(view[\.layout].value, inputs: inputs)
        let adapter = LayoutAdapter(mirrored: { environment.value.layoutDirection == .rightToLeft }) {
            layout?.value ?? container.value.layout
        }
        let contentOutputs = Content._makeView(
            view: _GraphValue(value: inputs.owner.apply { Attribute(LayoutContainerContentRule(container: view.value)) }),
            inputs: inputs.arranged(.custom(adapter))
        )
        var outputs = contentOutputs
        // Content that is a single view is not arranged by the container yet: it is its only subview.
        wrapNode(&outputs, owner: inputs.owner, isContainer: true) { child in
            child.arrangedBy === adapter ? child : adapter.engine(children: [child])
        }
        return outputs
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<LayoutContainer<L, Content>>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}

private struct LayoutContainerContentRule<L: Layout, Content: View>: Rule {
    let container: Attribute<LayoutContainer<L, Content>>

    var value: Content {
        container.value.content
    }
}
