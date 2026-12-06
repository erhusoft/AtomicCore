import Testing
import SwiftAttributeGraph
@_spi(Host) @testable import SAGCore

@Suite(.serialized) struct GraphHostTests {
    /// Checks whether `ancestor` is `node` or an explicit ancestor of `node` using native `Subgraph` parent accessors.
    static func isAncestor(_ ancestor: Subgraph, of node: Subgraph) -> Bool {
        if ancestor == node { return true }
        var visited: Set<Subgraph> = [node]
        var stack: [Subgraph] = [node]
        while let current = stack.popLast() {
            let count = current.parentCount
            for idx in 0..<count {
                let parent = current.parent(at: Int64(idx))
                if parent == ancestor { return true }
                if visited.insert(parent).inserted {
                    stack.append(parent)
                }
            }
        }
        return false
    }

    private final class UpdateCycleState {
        var events: [String] = []
        var ruleRuns = 0
    }

    private struct RootSummaryRule: Rule {
        let data: GraphHost.Data
        let state: UpdateCycleState

        var value: String {
            state.ruleRuns += 1
            let t = data.time.value.seconds
            let scale = data.environment.value.displayScale
            let tx = data.transaction.value.id
            let uSeed = data.updateSeed.value.value
            let tSeed = data.transactionSeed.value.value
            let hidden = data.isHiddenForReuse.value
            let keys = data.hostPreferenceKeys.value.count
            state.events.append("ruleRun(\(state.ruleRuns))")
            return "t=\(Int(t)),s=\(Int(scale)),tx=\(tx),u=\(uSeed),ts=\(tSeed),h=\(hidden),k=\(keys)"
        }
    }

    private struct SumRule: Rule {
        let lhs: Attribute<Int>
        let rhs: Attribute<Int>

        var value: Int {
            lhs.value + rhs.value
        }
    }

    private struct ConstIntRule: Rule {
        let constant: Int

        var value: Int {
            constant
        }
    }

    private final class RenderBracketState {
        var log: [String] = []
        var ruleRuns = 0
    }

    private struct RenderOutputRule: Rule {
        let data: GraphHost.Data
        let state: RenderBracketState

        var value: String {
            state.ruleRuns += 1
            let t = Int(data.time.value.seconds)
            let s = Int(data.environment.value.displayScale)
            let u = data.updateSeed.value.value
            let ts = data.transactionSeed.value.value
            state.log.append("ruleRun(\(state.ruleRuns):t=\(t),s=\(s),u=\(u),ts=\(ts))")
            return "t=\(t),s=\(s),u=\(u),ts=\(ts)"
        }
    }

    private final class RetryPassState {
        var log: [String] = []
        var ruleRuns = 0
        var didEnqueueContinuation = false
    }

    private struct RetryOutputRule: Rule {
        unowned let host: GraphHost
        let data: GraphHost.Data
        let extraInput: Attribute<Int>
        let state: RetryPassState

        var value: String {
            state.ruleRuns += 1
            let t = Int(data.time.value.seconds)
            let u = data.updateSeed.value.value
            let x = extraInput.value
            state.log.append("ruleRun(\(state.ruleRuns):t=\(t),u=\(u),x=\(x))")
            if !state.didEnqueueContinuation {
                state.didEnqueueContinuation = true
                // During evaluation, enqueue a continuation write via continueTransaction (Update.enqueueAction)
                // that writes extraInput = 10, dirties the flagged rootOutput, and leaves needsTransaction == true (FASE2 §2.3, §3.1).
                let targetInput = extraInput
                let passState = state
                host.continueTransaction { _ in
                    passState.log.append("continueTransaction(x=10)")
                    targetInput.value = 10
                }
            }
            return "t=\(t),u=\(u),x=\(x)"
        }
    }

    @Test func creationBuildsContextTwoSubgraphsAndSevenGlobalHostInputsWithFASE4ScopePattern() {
        let sharedGraph = Graph()
        let outerSubgraph = Subgraph(graph: sharedGraph)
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
        #expect((data.globalSubgraph).isValid)
        #expect((data.rootSubgraph).isValid)
        #expect(data.globalSubgraph != data.rootSubgraph)
        #expect(Self.isAncestor(data.globalSubgraph, of: data.rootSubgraph))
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
        #expect(data.time.value == Time.zero)
        #expect(data.environment.value == EnvironmentValues())
        #expect(data.transaction.value == Transaction())
        #expect(data.updateSeed.value == VersionSeed.zero)
        #expect(data.transactionSeed.value == VersionSeed.zero)
        #expect(data.isHiddenForReuse.value == false)
        #expect(data.hostPreferenceKeys.value == PreferenceKeys())
        #expect(sharedGraph.counter(for: .transactions) == 0)

        // Verify child rootSubgraph owns none of the 7 host inputs (invalidating child leaves all 7 alive).
        (data.rootSubgraph).invalidate()
        #expect(sharedGraph.counter(for: .nodes) == baseNodes + 7)
        #expect(sharedGraph.counter(for: .subgraphs) == baseSubgraphs + 1)
    }

    @Test func updateCycleWithExplicitSetNeedsUpdateDeferredCallbackTransactionAndRootRuleRead() {
        let sharedGraph = Graph()
        let host = GraphHost(sharedGraph: sharedGraph)
        let data = host.data

        let state = UpdateCycleState()
        host.onUpdateCallback = {
            state.events.append("updateCallback")
        }

        // Create a root output rule inside data.rootSubgraph that reads the host's root inputs.
        let output: Attribute<String> = GraphHost.inScope(of: data.rootSubgraph, in: sharedGraph) {
            Attribute(RootSummaryRule(data: data, state: state))
        }

        // Initial read evaluates the rule once; no setNeedsUpdate was called, so updateCallback does not fire.
        #expect(output.value == "t=0,s=1,tx=0,u=0,ts=0,h=false,k=0")
        #expect(state.ruleRuns == 1)
        #expect(host.updateCallbackCount == 0)
        #expect(state.events == ["ruleRun(1)"])
        state.events.removeAll()

        // 1. State write entering via asyncTransaction queues the mutation; flushTransactions applies it and advances
        // transactionSeed without raising needsUpdate (FASE2 §2.1, §2.3: state mutations do not call setNeedsUpdate).
        host.asyncTransaction(Transaction(id: 7)) { host in
            state.events.append("mutation(1)")
            host.setTime(Time(seconds: 5.0))
            host.setEnvironment(EnvironmentValues(seed: 1, displayScale: 2.0))
        }
        #expect(host.hasPendingTransactions)
        #expect(state.events.isEmpty)

        // Renderer property invalidation explicitly calls setNeedsUpdate (FASE2 §2.1).
        host.setNeedsUpdate(mayDeferUpdate: true, values: [.environment, .time])
        #expect(host.invalidatedProperties == [.environment, .time])
        #expect(data.context.counter(for: .contextNeedsUpdate) == 1)
        #expect(sharedGraph.counter(for: .needsUpdate) == 1)
        #expect(host.updateCallbackCount == 0, "setNeedsUpdate only raises the flag; callback is deferred")

        // Flushing queued transactions applies the mutation and advances transactionSeed.
        host.flushTransactions()
        #expect(!host.hasPendingTransactions)
        #expect(state.events == ["mutation(1)"])

        // Reading an input attribute does NOT drain the update callback or clear needsUpdate [O, FASE2 §5 / HostPatternTests].
        #expect(data.time.value == Time(seconds: 5.0))
        #expect(host.updateCallbackCount == 0)
        #expect(data.context.counter(for: .contextNeedsUpdate) == 1)

        // Reading the root output rule drains the context's update callback BEFORE evaluating the rule, then lowers needsUpdate.
        let rendered = host.readRootOutput(output)
        #expect(rendered == "t=5,s=2,tx=7,u=0,ts=1,h=false,k=0")
        #expect(host.updateCallbackCount == 1)
        #expect(state.ruleRuns == 2)
        #expect(state.events == ["mutation(1)", "updateCallback", "ruleRun(2)"])
        #expect(data.context.counter(for: .contextNeedsUpdate) == 0)
        #expect(sharedGraph.counter(for: .needsUpdate) == 0)
        state.events.removeAll()

        // Re-reading the clean output rule neither re-runs the rule nor fires the update callback again.
        #expect(host.readRootOutput(output) == "t=5,s=2,tx=7,u=0,ts=1,h=false,k=0")
        #expect(host.updateCallbackCount == 1)
        #expect(state.ruleRuns == 2)
        #expect(state.events.isEmpty)

        // 2. A synchronous runTransaction writes inputs, bumps updateSeed, and updates the graph without setNeedsUpdate,
        // so the context update callback does not fire when the root output is read.
        host.runTransaction(Transaction(id: 9)) { host in
            state.events.append("mutation(2)")
            host.setHiddenForReuse(true)
        }
        #expect(host.readRootOutput(output) == "t=5,s=2,tx=9,u=1,ts=2,h=true,k=0")
        #expect(host.updateCallbackCount == 1, "no setNeedsUpdate -> no updateCallback")
        #expect(state.ruleRuns == 3)
        #expect(state.events == ["mutation(2)", "ruleRun(3)"])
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
            let attr = Attribute(value: 10)
            attr.flags = GraphHost.willInvalidateFlag
            return attr
        }
        let childUnflagged: Attribute<Int> = GraphHost.inScope(of: rootSubgraph, in: sharedGraph) {
            Attribute(value: 20)
        }
        let childFlagged: Attribute<Int> = GraphHost.inScope(of: rootSubgraph, in: sharedGraph) {
            let attr = Attribute(SumRule(lhs: globalFlagged, rhs: childUnflagged))
            attr.flags = GraphHost.willInvalidateFlag
            return attr
        }

        #expect(childFlagged.value == 30)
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
        _ = globalSubgraph.addObserver {
            log.append("invalidate(globalSubgraph)")
        }
        _ = rootSubgraph.addObserver {
            log.append("invalidate(rootSubgraph)")
        }
        host.onDidClearContext = {
            log.append("clearContext(isNil=\(data.context.context == nil),subgraphs=\(sharedGraph.counter(for: .subgraphs)))")
        }
        host.onDidInvalidateGraphContext = {
            log.append("invalidateGraphContext")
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
            "invalidateGraphContext",
            "Update.end",
        ])

        // Principle 2 of AGENTS.md: live nodes and subgraphs return to the base, nothing persistent leaks.
        #expect(sharedGraph.counter(for: .nodes) == baseNodes)
        #expect(sharedGraph.nodeCount == baseNodeCount)
        #expect(sharedGraph.counter(for: .subgraphs) == baseSubgraphs)
        #expect(!(globalSubgraph).isValid)
        #expect(!(rootSubgraph).isValid)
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
            Attribute(ConstIntRule(constant: 42))
        }
        #expect(sharedGraph.counter(for: .nodes) == baseNodes + 8)
        #expect(sharedGraph.counter(for: .subgraphs) == baseSubgraphs + 2)

        host = nil

        #expect(sharedGraph.counter(for: .nodes) == baseNodes)
        #expect(sharedGraph.nodeCount == baseNodeCount)
        #expect(sharedGraph.counter(for: .subgraphs) == baseSubgraphs)
        #expect(!rootSubgraph.isValid)
        #expect(context.context == nil)
        #expect(GraphHost.from(context: context) == nil)
    }

    @Test func uninstantiateFreesChildSubgraphRecreatesItAndPreservesSevenGlobalInputs() {
        let sharedGraph = Graph()
        let baseNodes = sharedGraph.counter(for: .nodes)
        let baseSubgraphs = sharedGraph.counter(for: .subgraphs)
        let baseNodeCount = sharedGraph.nodeCount

        let host = GraphHost(sharedGraph: sharedGraph)
        let oldRoot = host.data.rootSubgraph

        _ = GraphHost.inScope(of: oldRoot, in: sharedGraph) {
            Attribute(ConstIntRule(constant: 123))
        }
        #expect(sharedGraph.counter(for: .nodes) == baseNodes + 8)
        #expect(sharedGraph.counter(for: .subgraphs) == baseSubgraphs + 2)

        host.uninstantiate(immediately: true)

        let newRoot = host.data.rootSubgraph
        #expect(!(oldRoot).isValid)
        #expect((newRoot).isValid)
        #expect(newRoot != oldRoot)
        #expect(Self.isAncestor(host.data.globalSubgraph, of: newRoot))
        #expect(sharedGraph.counter(for: .nodes) == baseNodes + 7, "only the 7 global host inputs survive")
        #expect(sharedGraph.nodeCount == baseNodeCount + 7)
        #expect(sharedGraph.counter(for: .subgraphs) == baseSubgraphs + 2, "globalSubgraph + recreated child rootSubgraph")
    }

    @Test func renderTransactionBracketSeparatesUpdateOutputsFromWeakRootOutputRead() {
        let sharedGraph = Graph()
        let host = GraphHost(sharedGraph: sharedGraph)
        let data = host.data

        let state = RenderBracketState()
        let updateObserverToken = Update.addObserver(
            onBegin: { state.log.append("Update.begin") },
            onEnd: { state.log.append("Update.end") }
        )
        defer { Update.removeObserver(updateObserverToken) }

        host.onUpdateCallback = {
            state.log.append("updateCallback")
        }

        var instantiatedOutput: Attribute<String>?
        host.onInstantiateOutputs = { host in
            state.log.append("instantiateOutputs")
            let d = host.data
            let out: Attribute<String> = GraphHost.inScope(of: d.rootSubgraph, in: d.graph) {
                let r = Attribute(RenderOutputRule(data: d, state: state))
                r.flags = GraphHost.updateOutputsFlag
                return r
            }
            instantiatedOutput = out
        }

        // Before updateOutputs: not yet instantiated, no rule runs, no callback drains.
        #expect(!host.isInstantiated)
        #expect(state.ruleRuns == 0)

        // Queue a write via asyncTransaction and raise setNeedsUpdate via renderer property invalidation.
        host.asyncTransaction(Transaction(id: 1)) { host in
            state.log.append("mutation(1)")
            host.setEnvironment(EnvironmentValues(seed: 1, displayScale: 2.0))
        }
        host.setNeedsUpdate(mayDeferUpdate: true, values: [.environment])
        #expect(host.updateCallbackCount == 0)

        // Run a full render pass at t=10 reading the root output via WeakAttribute AFTER updateOutputs(at:),
        // inside Update.begin / flushTransactions / ClearUpdate / updateOutputs / GetWeakValue / SetUpdate / Update.end (FASE2 §3.1-3.2).
        let rendered1: String? = host.render(at: Time(seconds: 10.0)) { host in
            guard let out = instantiatedOutput else { return nil }
            let val = host.readWeakRootOutput(WeakAttribute(out))
            state.log.append("readWeak(\(val ?? "nil"))")
            return val
        }

        #expect(host.isInstantiated)
        #expect(rendered1 == "t=10,s=2,u=1,ts=1")
        #expect(state.ruleRuns == 1, "rule evaluated during AGSubgraphUpdate in updateOutputs; reading weak output afterward does not re-run it")
        #expect(host.updateCallbackCount == 1, "updateCallback is delivered once before flagged output rules run")
        // Native AG::Subgraph::update delivers the pending callback before traversing attributes (HALLAZGOS-VALUES.md §34).
        #expect(state.log == [
            "Update.begin",
            "mutation(1)",
            "instantiateOutputs",
            "updateCallback",
            "ruleRun(1:t=10,s=2,u=1,ts=1)",
            "readWeak(t=10,s=2,u=1,ts=1)",
            "Update.end",
        ])
        state.log.removeAll()

        // Second render pass at t=20 without setNeedsUpdate: instantiateOutputs is not called again, updateCallback does
        // not fire, updateOutputs advances time & updateSeed and evaluates the rule once, weak read reads cached value.
        let rendered2: String? = host.render(at: Time(seconds: 20.0)) { host in
            let val = host.readWeakRootOutput(WeakAttribute(instantiatedOutput!))
            state.log.append("readWeak(\(val ?? "nil"))")
            return val
        }
        #expect(rendered2 == "t=20,s=2,u=2,ts=1")
        #expect(state.ruleRuns == 2)
        #expect(host.updateCallbackCount == 1)
        #expect(state.log == [
            "Update.begin",
            "ruleRun(2:t=20,s=2,u=2,ts=1)",
            "readWeak(t=20,s=2,u=2,ts=1)",
            "Update.end",
        ])
    }

    @Test func writeEnqueuedDuringUpdateOutputsTriggersImmediateRetryInSameRenderPass() {
        let sharedGraph = Graph()
        let host = GraphHost(sharedGraph: sharedGraph)
        let data = host.data

        let state = RetryPassState()

        let extraInput: Attribute<Int> = GraphHost.inScope(of: data.globalSubgraph, in: sharedGraph) {
            Attribute(value: 1)
        }
        let rootOutput: Attribute<String> = GraphHost.inScope(of: data.rootSubgraph, in: sharedGraph) {
            let r = Attribute(RetryOutputRule(host: host, data: data, extraInput: extraInput, state: state))
            r.flags = GraphHost.updateOutputsFlag
            return r
        }

        host.setNeedsUpdate(mayDeferUpdate: true, values: [.time])
        #expect(host.updateCallbackCount == 0)

        let finalValue: String? = host.render(at: Time(seconds: 3.0)) { host in
            let val = host.readWeakRootOutput(WeakAttribute(rootOutput))
            state.log.append("readWeak(\(val ?? "nil"))")
            return val
        }

        // First pass runs ruleRun(1) -> enqueues continueTransaction.
        // Closure #2 of render (FASE2 §3.1) dispatches actions (running continueTransaction, which dirties rootOutput),
        // sees AGSubgraphIsDirty (needsTransaction == true), and retries beginNextUpdate + updateOutputs -> ruleRun(2)
        // before reading the weak root output once at the end.
        #expect(finalValue == "t=3,u=2,x=10")
        #expect(state.ruleRuns == 2, "rule ran once in initial pass and once in the retry pass")
        #expect(host.updateCallbackCount == 1, "updateCallback drained only once across the render pass and retry")
        #expect(!host.needsTransaction, "subgraph is clean after retry completes")
        #expect(state.log == [
            "ruleRun(1:t=3,u=1,x=1)",
            "continueTransaction(x=10)",
            "ruleRun(2:t=3,u=2,x=10)",
            "readWeak(t=3,u=2,x=10)",
        ])
    }
}
