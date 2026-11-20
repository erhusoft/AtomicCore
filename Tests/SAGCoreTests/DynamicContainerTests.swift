import Testing
import SwiftAttributeGraph
@_spi(Host) @testable import SAGCore

extension GraphHostTests {
    @Suite(.serialized) struct DynamicContainerTests {
        private enum ItemOutputKey: ViewOutputKey {
            typealias Value = String
        }

        private enum ProbeFlag {
            static let marker = AttributeFlags(rawValue: 0x10)
        }

        @Test func step1CreationBuildsChildSubgraphsAndOwnedOutputsAndRestoresCurrentSubgraph() {
            let sharedGraph = Graph()
            let outerSubgraph = sharedGraph.makeSubgraph(parent: sharedGraph.rootSubgraph)
            Subgraph.current = outerSubgraph
            defer { Subgraph.current = nil }

            let host = GraphHost(sharedGraph: sharedGraph)
            let parent = host.data.rootSubgraph
            let rootInputs = ViewInputs(base: GraphInputs(host: host), owner: parent)

            let baseNodes = sharedGraph.nodeCount
            let baseSubgraphs = sharedGraph.liveSubgraphCount

            let container = DynamicContainer<String>(
                graph: sharedGraph,
                parent: parent,
                inputs: rootInputs
            ) { id, itemInputs in
                #expect(itemInputs.base.time == host.data.time)
                #expect(itemInputs.base.environment == host.data.environment)
                #expect(itemInputs.base.transaction == host.data.transaction)
                let rule = sharedGraph.makeRule({ "item:\(id)" }, comparison: .equatableUnlessPOD)
                sharedGraph.setFlags(ProbeFlag.marker, for: rule)
                var outs = ViewOutputs()
                outs[ItemOutputKey.self] = rule
                return outs
            }

            container.update(ids: ["a", "b", "c"])

            #expect(container.items.count == 3)
            #expect(container.items.map(\.id) == ["a", "b", "c"])
            #expect(sharedGraph.nodeCount == baseNodes + 3)
            #expect(sharedGraph.liveSubgraphCount == baseSubgraphs + 3)
            #expect(Subgraph.current == outerSubgraph)

            for item in container.items {
                #expect(item.phase == .inserted)
                #expect(sharedGraph.isValid(item.subgraph))
                #expect(item.subgraph != parent)
                #expect(sharedGraph.isAncestor(parent, of: item.subgraph))
                #expect(sharedGraph.graphContext(of: item.subgraph) === host.data.context)
                // Each item's rule was created inside item.subgraph.
                #expect(sharedGraph.intersects(item.subgraph, flags: ProbeFlag.marker))
                let rule = try! #require(item.outputs[ItemOutputKey.self])
                #expect(sharedGraph.value(of: rule) == "item:\(item.id)")
            }
        }
    }
}
