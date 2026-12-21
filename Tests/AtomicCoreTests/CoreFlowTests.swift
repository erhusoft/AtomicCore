import Testing
@_spi(Host) import AtomicCore
import AtomicGraph

@Suite("CoreFlowTests")
@MainActor
struct CoreFlowTests {
    private func child(width: Double, height: Double) -> LayoutEngineBox {
        LayoutEngineBox { _ in LayoutSize(width: width, height: height) }
    }

    /// End to end on the core: a prioritized row is resolved, its origins become display list items through the item
    /// rule, the host renders them headless, and the rendered frames match the layout placements.
    @Test
    func layoutPlacementsBecomeRenderedDisplayItems() {
        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)
        let renderer = HeadlessViewRenderer(host: host)
        let root = host.data.rootSubgraph

        let children = [
            PrioritizedChild(engine: child(width: 10, height: 20), priority: 0),
            PrioritizedChild(engine: child(width: 30, height: 5), priority: 0),
        ]
        let proposal = ProposedLayoutSize(width: 80, height: nil)
        let origins = PrioritizedStack.placements(children: children, spacing: 4, proposal: proposal)
        let resolved = PrioritizedStack.resolve(children: children, spacing: 4, proposal: proposal)

        let rendered: [DisplayListItem] = GraphHost.inScope(of: root, in: graph) {
            var items: [DisplayListItem] = []
            for index in children.indices {
                let position = Attribute(value: origins[index])
                let containerPosition = Attribute(value: LayoutPoint(x: 0, y: 0))
                let view = Attribute(value: index)
                let styles = Attribute(value: 0)
                let size = Attribute(value: LayoutSize(width: resolved.widths[index], height: resolved.heights[index]))
                let environment = Attribute(value: EnvironmentValues())
                let transform = Attribute(value: 0)
                let insets = Attribute(value: LayoutInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                let rule = DisplayListItemRule(
                    identity: UInt32(index),
                    versionSource: host.displayVersionSource,
                    position: position,
                    containerPosition: containerPosition,
                    view: view,
                    styles: styles,
                    size: size,
                    environment: environment,
                    transform: transform,
                    insets: insets
                )
                let attr = Attribute(rule)
                items.append(attr.value)
            }
            return items
        }

        let frames = renderer.render(at: Time(seconds: 0)) { _ in
            rendered.map { $0.frame }
        }
        #expect(frames == origins)
    }
}
