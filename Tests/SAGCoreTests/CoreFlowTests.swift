import Testing
@_spi(Host) import SAGCore
import SwiftAttributeGraph

@Suite("CoreFlowTests")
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
                let position = graph.makeInput(origins[index])
                let containerPosition = graph.makeInput(LayoutPoint(x: 0, y: 0))
                let view = graph.makeInput(index)
                let styles = graph.makeInput(0)
                let size = graph.makeInput(LayoutSize(width: resolved.widths[index], height: resolved.heights[index]))
                let environment = graph.makeInput(EnvironmentValues())
                let transform = graph.makeInput(0)
                let insets = graph.makeInput(LayoutInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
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
                let attr = graph.makeStatefulRule(rule)
                items.append(graph.value(of: attr))
            }
            return items
        }

        let frames = renderer.render(at: Time(seconds: 0)) { _ in
            rendered.map { $0.frame }
        }
        #expect(frames == origins)
    }
}
