import SwiftAttributeGraph

/// The minimal host of an attribute graph (`SwiftUI.GraphHost` and `SwiftUI.GraphHost.Data` in Apple's SwiftUICore
/// [O, FASE2 §1-4]).
///
/// `GraphHost` owns a `Data` value containing a shared `GraphContext` (`AGGraphCreateShared`), a `globalSubgraph`
/// (`AGSubgraphCreate`), the seven root input attributes created in `globalSubgraph`, and a child `rootSubgraph`
/// (`AGSubgraphCreate` + `AGSubgraphAddChild`) [O, FASE2 §1.1, FASE4 §2, FASE5 §2].
@_spi(Host) public final class GraphHost {
    /// The graph, context, subgraphs, and seven root input attributes of a `GraphHost` (`SwiftUI.GraphHost.Data`
    /// [O, FASE2 §1.1, §4, FASE5 §2]).
    @_spi(Host) public struct Data {
        /// The underlying attribute graph.
        @_spi(Host) public let graph: Graph

        /// The graph context created for this host (`AGGraphCreateShared` [O, FASE2 §1.1]).
        @_spi(Host) public let context: GraphContext

        /// The host's global subgraph that owns the seven root input attributes [O, FASE2 §1.1, §4].
        @_spi(Host) public let globalSubgraph: Subgraph

        /// The child subgraph of `globalSubgraph` where root outputs are instantiated and which is recreated on
        /// `uninstantiate` [O, FASE2 §1.1, §1.4, §4].
        @_spi(Host) public internal(set) var rootSubgraph: Subgraph

        /// Root time input (`GraphHost.Data.$time`, `External<Time>` [O, FASE2 §1.1, FASE5 §2]).
        @_spi(Host) public let time: Attribute<Time>

        /// Root environment input (`GraphHost.Data.$environment` [O, FASE5 §2]).
        @_spi(Host) public let environment: Attribute<EnvironmentValues>

        /// Root transaction input (`GraphHost.Data.$transaction` [O, FASE5 §2]).
        @_spi(Host) public let transaction: Attribute<Transaction>

        /// Root update seed input (`GraphHost.Data.$updateSeed` [O, FASE5 §2]; `VersionSeed` type is [?]).
        @_spi(Host) public let updateSeed: Attribute<VersionSeed>

        /// Root transaction seed input (`GraphHost.Data.$transactionSeed` [O, FASE5 §2]; `VersionSeed` type is [?]).
        @_spi(Host) public let transactionSeed: Attribute<VersionSeed>

        /// Root hidden-for-reuse input (`GraphHost.Data.$isHiddenForReuse` [O, FASE5 §2]; `Bool` type is [?]).
        @_spi(Host) public let isHiddenForReuse: Attribute<Bool>

        /// Root host preference keys input (`GraphHost.Data.$hostPreferenceKeys` [O, FASE5 §2, FASE6 §2]).
        @_spi(Host) public let hostPreferenceKeys: Attribute<PreferenceKeys>

        /// Creates the host's graph context, global and child subgraphs, and seven root input attributes following
        /// `GraphHost.Data.init()` (`0x1e7679388` [O, FASE2 §1.1]) and the FASE4 §2/§3 owner-scope pattern
        /// (`ClearUpdate; GetCurrent; SetCurrent; create; SetCurrent(previous); SetUpdate`).
        @_spi(Host) public init(sharedGraph: Graph = Graph()) {
            self.graph = sharedGraph
            let context = sharedGraph.makeSharedContext()
            self.context = context

            let global = context.makeSubgraph(parent: sharedGraph.rootSubgraph)
            self.globalSubgraph = global

            let (inputs, child) = GraphHost.inScope(of: global, in: sharedGraph) {
                let time = sharedGraph.makeInput(Time.zero, comparison: .equatableUnlessPOD)
                let environment = sharedGraph.makeInput(EnvironmentValues(), comparison: .equatableUnlessPOD)
                let transaction = sharedGraph.makeInput(Transaction(), comparison: .equatableUnlessPOD)
                let updateSeed = sharedGraph.makeInput(VersionSeed.zero, comparison: .equatableUnlessPOD)
                let transactionSeed = sharedGraph.makeInput(VersionSeed.zero, comparison: .equatableUnlessPOD)
                let isHiddenForReuse = sharedGraph.makeInput(false, comparison: .equatableUnlessPOD)
                let hostPreferenceKeys = sharedGraph.makeInput(PreferenceKeys(), comparison: .equatableUnlessPOD)

                let child = context.makeSubgraph(parent: global)
                sharedGraph.addChild(child, to: global)
                return ((time, environment, transaction, updateSeed, transactionSeed, isHiddenForReuse, hostPreferenceKeys), child)
            }

            self.time = inputs.0
            self.environment = inputs.1
            self.transaction = inputs.2
            self.updateSeed = inputs.3
            self.transactionSeed = inputs.4
            self.isHiddenForReuse = inputs.5
            self.hostPreferenceKeys = inputs.6
            self.rootSubgraph = child
        }
    }

    /// The host's underlying graph data (`GraphHost.Data`).
    @_spi(Host) public private(set) var data: Data

    /// Creates a `GraphHost` over `data`, registering the update callback, cross-context invalidation callback, and
    /// opaque context pointer (`GraphHost.init(data:)`, `0x1e7679888` [O, FASE2 §1.3]).
    @_spi(Host) public init(data: Data) {
        self.data = data
        data.context.context = UnsafeRawPointer(Unmanaged.passUnretained(self).toOpaque())
    }

    /// Convenience initializer that creates a new `Data` on `sharedGraph` and wraps it in a `GraphHost`.
    @_spi(Host) public convenience init(sharedGraph: Graph = Graph()) {
        self.init(data: Data(sharedGraph: sharedGraph))
    }

    /// Recovers the `GraphHost` stored in `context.context` (`AGGraphGetContext` [O, FASE2 §1.3]), or `nil` if cleared.
    @_spi(Host) public static func from(context: GraphContext) -> GraphHost? {
        guard let raw = context.context else { return nil }
        return Unmanaged<GraphHost>.fromOpaque(raw).takeUnretainedValue()
    }

    /// Executes `body` with `subgraph` installed as `Subgraph.current` and update state cleared (`ClearUpdate;
    /// GetCurrent; SetCurrent(subgraph); body(); SetCurrent(previous); SetUpdate` [O, FASE4 §2/§3]).
    ///
    /// In `SwiftAttributeGraph`, setting `Subgraph.current = nil` clears the thread-local getter without restoring
    /// `graph.currentSubgraph`, so when `previous` is `nil` we restore `graph.rootSubgraph` first and then clear
    /// `Subgraph.current` to `nil`.
    @_spi(Host) public static func inScope<T>(of subgraph: Subgraph, in graph: Graph, _ body: () -> T) -> T {
        let token = Graph.clearUpdate()
        let previous = Subgraph.current
        Subgraph.current = subgraph
        defer {
            if let previous, graph.isValid(previous) {
                Subgraph.current = previous
            } else {
                Subgraph.current = graph.rootSubgraph
                Subgraph.current = nil
            }
            Graph.setUpdate(token)
        }
        return body()
    }
}
