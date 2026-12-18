import AtomicGraph

/// A collection of layout subviews (`SwiftUI.LayoutSubviews`).
public struct LayoutSubviews: RandomAccessCollection {
    public typealias Element = LayoutSubview
    public typealias Index = Int

    private let subviews: [LayoutSubview]

    @_spi(Host) public init(subviews: [LayoutSubview]) {
        self.subviews = subviews
    }

    public var startIndex: Int { subviews.startIndex }
    public var endIndex: Int { subviews.endIndex }
    public subscript(position: Int) -> LayoutSubview { subviews[position] }
}

/// Where a custom layout placed its subviews while it was placing them.
final class LayoutPlacements {
    var rects: [Int: LayoutRect] = [:]
}

/// A subview proxy provided to a custom layout container (`SwiftUI.LayoutSubview`).
public struct LayoutSubview {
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

    /// The space the subview wants around it: the standard 8 points on every side.
    public var spacing: ViewSpacing {
        ViewSpacing(top: 8, leading: 8, bottom: 8, trailing: 8)
    }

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
public protocol Layout: Sendable {
    /// Cache storage used by the layout algorithm.
    associatedtype Cache = Void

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
                           subviews: LayoutSubviews, cache: inout Self.Cache) -> Double?

    /// Where the container's vertical guide is.
    func explicitAlignment(of guide: VerticalAlignment, in bounds: LayoutRect, proposal: ProposedLayoutSize,
                           subviews: LayoutSubviews, cache: inout Self.Cache) -> Double?
}

extension Layout {
    /// The space the container wants around it: what its subviews want, together.
    public func spacing(subviews: LayoutSubviews, cache: inout Self.Cache) -> ViewSpacing {
        subviews.reduce(ViewSpacing.zero) { $0.union($1.spacing) }
    }

    /// Where the container's guide is; `nil` leaves it at its default. It is not used yet.
    public func explicitAlignment(of guide: HorizontalAlignment, in bounds: LayoutRect, proposal: ProposedLayoutSize,
                                  subviews: LayoutSubviews, cache: inout Self.Cache) -> Double? {
        nil
    }

    /// Where the container's guide is; `nil` leaves it at its default. It is not used yet.
    public func explicitAlignment(of guide: VerticalAlignment, in bounds: LayoutRect, proposal: ProposedLayoutSize,
                                  subviews: LayoutSubviews, cache: inout Self.Cache) -> Double? {
        nil
    }
}

extension Layout where Cache == Void {
    public func makeCache(subviews: LayoutSubviews) -> Void {
        ()
    }

    public func updateCache(_ cache: inout Void, subviews: LayoutSubviews) {
        // Default no-op
    }
}

extension Layout {
    /// Calls the layout as a function to produce a layout-driven container view.
    public func callAsFunction<Content: View>(@ViewBuilder _ content: () -> Content) -> LayoutContainer<Self, Content> {
        LayoutContainer(layout: self, content: content())
    }
}

/// A view container that arranges its content using a custom `Layout`.
public struct LayoutContainer<L: Layout, Content: View>: View {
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
        let adapter = LayoutAdapter(mirrored: { environment.value.layoutDirection == .rightToLeft }) {
            container.value.layout
        }
        let contentOutputs = Content._makeView(
            view: _GraphValue(value: inputs.owner.apply { Attribute(LayoutContainerContentRule(container: view.value)) }),
            inputs: inputs.arranged(.custom(adapter))
        )
        var outputs = contentOutputs
        // Content that is a single view is not arranged by the container yet: it is its only subview.
        wrapNode(&outputs, owner: inputs.owner) { child in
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
