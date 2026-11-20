import Testing
import SwiftAttributeGraph
@_spi(Host) @testable import SAGCore

@Suite(.serialized) struct GraphHostTests {
    @Test func creationBuildsContextTwoSubgraphsAndSevenGlobalHostInputsWithFASE4ScopePattern() {
        let sharedGraph = Graph()
        let outerSubgraph = sharedGraph.makeSubgraph(parent: sharedGraph.rootSubgraph)
        Subgraph.current = outerSubgraph
        defer { Subgraph.current = nil }

        let baseNodes = sharedGraph.counter(for: .nodes)
        let baseSubgraphs = sharedGraph.counter(for: .subgraphs)

        let host = GraphHost(sharedGraph: sharedGraph)
        let data = host.data

        // 1. A shared context on the engine graph with its user context pointer set to the host (FASE2 §1.1, §1.3).
        #expect(data.graph === sharedGraph)
        #expect(data.context.owningGraph === sharedGraph)
        #expect(data.context !== sharedGraph.defaultContext)
        #expect(data.context.context != nil)
        #expect(GraphHost.from(context: data.context) === host)

        // 2. Two subgraphs: globalSubgraph and child rootSubgraph linked under globalSubgraph (FASE2 §1.1, FASE4 §2).
        #expect(sharedGraph.isValid(data.globalSubgraph))
        #expect(sharedGraph.isValid(data.rootSubgraph))
        #expect(data.globalSubgraph != data.rootSubgraph)
        #expect(sharedGraph.isAncestor(data.globalSubgraph, of: data.rootSubgraph))
        #expect(sharedGraph.graphContext(of: data.globalSubgraph) === data.context)
        #expect(sharedGraph.graphContext(of: data.rootSubgraph) === data.context)
        #expect(sharedGraph.counter(for: .subgraphs) == baseSubgraphs + 2)

        // 3. The previous current subgraph was restored after creation (FASE4 §2/§3).
        #expect(Subgraph.current == outerSubgraph)

        // 4. Seven host input attributes owned by globalSubgraph (FASE2 §1.1, §4, FASE5 §2).
        #expect(sharedGraph.counter(for: .nodes) == baseNodes + 7)
        let sevenInputs: [AnyAttribute] = [
            data.time.erased,
            data.environment.erased,
            data.transaction.erased,
            data.updateSeed.erased,
            data.transactionSeed.erased,
            data.isHiddenForReuse.erased,
            data.hostPreferenceKeys.erased,
        ]
        #expect(Set(sevenInputs).count == 7)
        #expect(sharedGraph.graphContext(of: data.time) === data.context)
        #expect(sharedGraph.graphContext(of: data.environment) === data.context)
        #expect(sharedGraph.graphContext(of: data.transaction) === data.context)
        #expect(sharedGraph.graphContext(of: data.updateSeed) === data.context)
        #expect(sharedGraph.graphContext(of: data.transactionSeed) === data.context)
        #expect(sharedGraph.graphContext(of: data.isHiddenForReuse) === data.context)
        #expect(sharedGraph.graphContext(of: data.hostPreferenceKeys) === data.context)

        // Verify initial values of the 7 attributes can be read without running rules.
        #expect(sharedGraph.value(of: data.time) == Time.zero)
        #expect(sharedGraph.value(of: data.environment) == EnvironmentValues())
        #expect(sharedGraph.value(of: data.transaction) == Transaction())
        #expect(sharedGraph.value(of: data.updateSeed) == VersionSeed.zero)
        #expect(sharedGraph.value(of: data.transactionSeed) == VersionSeed.zero)
        #expect(sharedGraph.value(of: data.isHiddenForReuse) == false)
        #expect(sharedGraph.value(of: data.hostPreferenceKeys) == PreferenceKeys())
        #expect(sharedGraph.counter(for: .transactions) == 0)

        // Verify child rootSubgraph owns none of the 7 host inputs (invalidating child leaves all 7 alive).
        sharedGraph.invalidate(data.rootSubgraph)
        #expect(sharedGraph.counter(for: .nodes) == baseNodes + 7)
        #expect(sharedGraph.counter(for: .subgraphs) == baseSubgraphs + 1)
    }

    @Test func updateCycleWithExplicitSetNeedsUpdateDeferredCallbackTransactionAndRootRuleRead() {
        let sharedGraph = Graph()
        let host = GraphHost(sharedGraph: sharedGraph)
        let data = host.data

        var events: [String] = []
        var ruleRuns = 0
        host.onUpdateCallback = {
            events.append("updateCallback")
        }

        // Create a root output rule inside data.rootSubgraph that reads the host's root inputs.
        let output: Attribute<String> = GraphHost.inScope(of: data.rootSubgraph, in: sharedGraph) {
            sharedGraph.makeRule({
                ruleRuns += 1
                let t = data.time.value.seconds
                let scale = data.environment.value.displayScale
                let tx = data.transaction.value.id
                let uSeed = data.updateSeed.value.value
                let tSeed = data.transactionSeed.value.value
                let hidden = data.isHiddenForReuse.value
                let keys = data.hostPreferenceKeys.value.count
                events.append("ruleRun(\(ruleRuns))")
                return "t=\(Int(t)),s=\(Int(scale)),tx=\(tx),u=\(uSeed),ts=\(tSeed),h=\(hidden),k=\(keys)"
            }, comparison: .equatableUnlessPOD)
        }

        // Initial read evaluates the rule once; no setNeedsUpdate was called, so updateCallback does not fire.
        #expect(sharedGraph.value(of: output) == "t=0,s=1,tx=0,u=0,ts=0,h=false,k=0")
        #expect(ruleRuns == 1)
        #expect(host.updateCallbackCount == 0)
        #expect(events == ["ruleRun(1)"])
        events.removeAll()

        // 1. State write entering via asyncTransaction queues the mutation; flushTransactions applies it and advances
        // transactionSeed without raising needsUpdate (FASE2 §2.1, §2.3: state mutations do not call setNeedsUpdate).
        host.asyncTransaction(Transaction(id: 7)) { host in
            events.append("mutation(1)")
            host.setTime(Time(seconds: 5.0))
            host.setEnvironment(EnvironmentValues(seed: 1, displayScale: 2.0))
        }
        #expect(host.hasPendingTransactions)
        #expect(events.isEmpty)

        // Renderer property invalidation explicitly calls setNeedsUpdate (FASE2 §2.1).
        host.setNeedsUpdate(mayDeferUpdate: true, values: [.environment, .time])
        #expect(host.invalidatedProperties == [.environment, .time])
        #expect(data.context.counter(for: .contextNeedsUpdate) == 1)
        #expect(sharedGraph.counter(for: .needsUpdate) == 1)
        #expect(host.updateCallbackCount == 0, "setNeedsUpdate only raises the flag; callback is deferred")

        // Flushing queued transactions applies the mutation and advances transactionSeed.
        host.flushTransactions()
        #expect(!host.hasPendingTransactions)
        #expect(events == ["mutation(1)"])

        // Reading an input attribute does NOT drain the update callback or clear needsUpdate [O, FASE2 §5 / HostPatternTests].
        #expect(sharedGraph.value(of: data.time) == Time(seconds: 5.0))
        #expect(host.updateCallbackCount == 0)
        #expect(data.context.counter(for: .contextNeedsUpdate) == 1)

        // Reading the root output rule drains the context's update callback BEFORE evaluating the rule, then lowers needsUpdate.
        let rendered = host.readRootOutput(output)
        #expect(rendered == "t=5,s=2,tx=7,u=0,ts=1,h=false,k=0")
        #expect(host.updateCallbackCount == 1)
        #expect(ruleRuns == 2)
        #expect(events == ["mutation(1)", "updateCallback", "ruleRun(2)"])
        #expect(data.context.counter(for: .contextNeedsUpdate) == 0)
        #expect(sharedGraph.counter(for: .needsUpdate) == 0)
        events.removeAll()

        // Re-reading the clean output rule neither re-runs the rule nor fires the update callback again.
        #expect(host.readRootOutput(output) == "t=5,s=2,tx=7,u=0,ts=1,h=false,k=0")
        #expect(host.updateCallbackCount == 1)
        #expect(ruleRuns == 2)
        #expect(events.isEmpty)

        // 2. A synchronous runTransaction writes inputs, bumps updateSeed, and updates the graph without setNeedsUpdate,
        // so the context update callback does not fire when the root output is read.
        host.runTransaction(Transaction(id: 9)) { host in
            events.append("mutation(2)")
            host.setHiddenForReuse(true)
        }
        #expect(host.readRootOutput(output) == "t=5,s=2,tx=9,u=1,ts=2,h=true,k=0")
        #expect(host.updateCallbackCount == 1, "no setNeedsUpdate -> no updateCallback")
        #expect(ruleRuns == 3)
        #expect(events == ["mutation(2)", "ruleRun(3)"])
    }

    @Test func destructionFollowsFASE2OrderAndReturnsNodesAndSubgraphsToBase() {
        let sharedGraph = Graph()
        let baseNodes = sharedGraph.counter(for: .nodes)
        let baseNodeCount = sharedGraph.nodeCount
        let baseSubgraphs = sharedGraph.counter(for: .subgraphs)

        var log: [String] = []
        let updateObserverToken = Update.addObserver(
            onBegin: { log.append("Update.begin") },
            onEnd: { log.append("Update.end") }
        )
        defer { Update.removeObserver(updateObserverToken) }

        let host = GraphHost(sharedGraph: sharedGraph)
        let data = host.data
        let globalSubgraph = data.globalSubgraph
        let rootSubgraph = data.rootSubgraph

        // Create flagged attributes in globalSubgraph and rootSubgraph to verify AGSubgraphApply(0x4) order and mask.
        let globalFlagged: Attribute<Int> = GraphHost.inScope(of: globalSubgraph, in: sharedGraph) {
            let attr = sharedGraph.makeInput(10)
            sharedGraph.setFlags(GraphHost.willInvalidateFlag, for: attr)
            return attr
        }
        let childUnflagged: Attribute<Int> = GraphHost.inScope(of: rootSubgraph, in: sharedGraph) {
            sharedGraph.makeInput(20)
        }
        let childFlagged: Attribute<Int> = GraphHost.inScope(of: rootSubgraph, in: sharedGraph) {
            let attr = sharedGraph.makeRule { globalFlagged.value + childUnflagged.value }
            sharedGraph.setFlags(GraphHost.willInvalidateFlag, for: attr)
            return attr
        }

        #expect(sharedGraph.value(of: childFlagged) == 30)
        #expect(sharedGraph.counter(for: .nodes) == baseNodes + 7 + 3)
        #expect(sharedGraph.nodeCount == baseNodeCount + 7 + 3)
        #expect(sharedGraph.counter(for: .subgraphs) == baseSubgraphs + 2)

        host.onWillInvalidateAttribute = { attr in
            if attr == childFlagged.erased {
                log.append("apply(childFlagged)")
            } else if attr == globalFlagged.erased {
                log.append("apply(globalFlagged)")
            } else {
                log.append("apply(unexpected)")
            }
        }
        _ = sharedGraph.observe(globalSubgraph) {
            log.append("invalidate(globalSubgraph)")
        }
        _ = sharedGraph.observe(rootSubgraph) {
            log.append("invalidate(rootSubgraph)")
        }
        host.onDidClearContext = {
            log.append("clearContext(isNil=\(data.context.context == nil),subgraphs=\(sharedGraph.counter(for: .subgraphs)))")
        }
        host.onDidInvalidateGraphContext = {
            data.context.setNeedsUpdate()
            log.append("invalidateGraphContext(contextNeedsUpdate=\(data.context.counter(for: .contextNeedsUpdate)))")
        }

        host.invalidate()

        // Exact FASE2 §1.4 & FASE4 §4 destruction sequence:
        // 1. AGSubgraphApply(0x4) (`Graph.forEach(in: globalSubgraph, flags: 0x4)`: visits globalSubgraph then child rootSubgraph)
        // 2. Update.begin()
        // 3. AGSubgraphInvalidate(globalSubgraph) (notifies parent observer then child observer, frees all 10 nodes & 2 subgraphs)
        // 4. AGGraphSetContext(nil)
        // 5. AGGraphInvalidate(context)
        // 6. Update.end()
        #expect(log == [
            "apply(globalFlagged)",
            "apply(childFlagged)",
            "Update.begin",
            "invalidate(globalSubgraph)",
            "invalidate(rootSubgraph)",
            "clearContext(isNil=true,subgraphs=\(baseSubgraphs))",
            "invalidateGraphContext(contextNeedsUpdate=0)",
            "Update.end",
        ])

        // Principle 2 of AGENTS.md: live nodes and subgraphs return to the base, nothing persistent leaks.
        #expect(sharedGraph.counter(for: .nodes) == baseNodes)
        #expect(sharedGraph.nodeCount == baseNodeCount)
        #expect(sharedGraph.counter(for: .subgraphs) == baseSubgraphs)
        #expect(!sharedGraph.isValid(globalSubgraph))
        #expect(!sharedGraph.isValid(rootSubgraph))
        #expect(data.context.context == nil)
        #expect(GraphHost.from(context: data.context) == nil)
        #expect(host.isInvalidated)

        // Calling invalidate() a second time is idempotent.
        log.removeAll()
        host.invalidate()
        #expect(log.isEmpty)
    }

    @Test func deinitInvalidatesHostAndReturnsNodeCountToBase() {
        let sharedGraph = Graph()
        let baseNodes = sharedGraph.counter(for: .nodes)
        let baseNodeCount = sharedGraph.nodeCount
        let baseSubgraphs = sharedGraph.counter(for: .subgraphs)

        var host: GraphHost? = GraphHost(sharedGraph: sharedGraph)
        let context = host!.data.context
        let rootSubgraph = host!.data.rootSubgraph
        _ = GraphHost.inScope(of: rootSubgraph, in: sharedGraph) {
            sharedGraph.makeRule { 42 }
        }
        #expect(sharedGraph.counter(for: .nodes) == baseNodes + 8)
        #expect(sharedGraph.counter(for: .subgraphs) == baseSubgraphs + 2)

        host = nil

        #expect(sharedGraph.counter(for: .nodes) == baseNodes)
        #expect(sharedGraph.nodeCount == baseNodeCount)
        #expect(sharedGraph.counter(for: .subgraphs) == baseSubgraphs)
        #expect(context.context == nil)
        context.setNeedsUpdate()
        #expect(context.counter(for: .contextNeedsUpdate) == 0, "invalidated context ignores setNeedsUpdate")
    }

    @Test func uninstantiateFreesChildSubgraphRecreatesItAndPreservesSevenGlobalInputs() {
        let sharedGraph = Graph()
        let baseNodes = sharedGraph.counter(for: .nodes)
        let baseSubgraphs = sharedGraph.counter(for: .subgraphs)
        let baseNodeCount = sharedGraph.nodeCount

        let host = GraphHost(sharedGraph: sharedGraph)
        let oldRoot = host.data.rootSubgraph

        _ = GraphHost.inScope(of: oldRoot, in: sharedGraph) {
            sharedGraph.makeRule { 123 }
        }
        #expect(sharedGraph.counter(for: .nodes) == baseNodes + 8)
        #expect(sharedGraph.counter(for: .subgraphs) == baseSubgraphs + 2)

        host.uninstantiate(immediately: true)

        let newRoot = host.data.rootSubgraph
        #expect(!sharedGraph.isValid(oldRoot))
        #expect(sharedGraph.isValid(newRoot))
        #expect(newRoot != oldRoot)
        #expect(sharedGraph.isAncestor(host.data.globalSubgraph, of: newRoot))
        #expect(sharedGraph.counter(for: .nodes) == baseNodes + 7, "only the 7 global host inputs survive")
        #expect(sharedGraph.nodeCount == baseNodeCount + 7)
        #expect(sharedGraph.counter(for: .subgraphs) == baseSubgraphs + 2, "globalSubgraph + recreated child rootSubgraph")
    }
}
