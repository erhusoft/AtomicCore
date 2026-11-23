import SwiftAttributeGraph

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

/// A subview proxy provided to a custom layout container (`SwiftUI.LayoutSubview`).
public struct LayoutSubview {
    private let engine: LayoutEngineBox

    @_spi(Host) public init(engine: LayoutEngineBox) {
        self.engine = engine
    }

    /// Measures the subview in the given proposed size.
    public func sizeThatFits(_ proposal: ProposedLayoutSize) -> LayoutSize {
        engine.size(proposal)
    }

    /// Places the subview at a point in the parent coordinate space.
    public func place(at position: LayoutPoint, proposal: ProposedLayoutSize) {
        // Placement recorded by the layout engine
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
}

extension Layout {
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
        let contentOutputs = Content._makeView(
            view: _GraphValue(value: inputs.owner.graph.makeRule(LayoutContainerContentRule(container: view.value))),
            inputs: inputs
        )

        var outputs = contentOutputs
        let graph = inputs.owner.graph

        let childComputer = contentOutputs[LayoutOutputKey.self]
        let childEngine = childComputer.map { graph.value(of: $0).engine } ?? LayoutEngineBox { _ in LayoutSize(width: 0, height: 0) }

        let l = graph.value(of: view.value).layout
        let subview = LayoutSubview(engine: childEngine)
        let subviews = LayoutSubviews(subviews: [subview])

        let engine = LayoutEngineBox { proposal in
            var cache = l.makeCache(subviews: subviews)
            return l.sizeThatFits(proposal: proposal, subviews: subviews, cache: &cache)
        }
        let computer = graph.makeInput(LayoutComputer(engine: engine, generation: 1))
        outputs[LayoutOutputKey.self] = computer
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
