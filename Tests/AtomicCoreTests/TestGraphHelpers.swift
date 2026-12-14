import AtomicGraph

extension Graph {
    var nodeCount: Int { Int(counter(for: .nodes)) }
    var liveSubgraphCount: Int { Int(counter(for: .subgraphs)) }
}
