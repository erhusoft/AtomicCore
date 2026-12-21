import Testing
import AtomicGraph
@_spi(Host) @testable import AtomicCore

extension GraphHostTests {
    @Suite(.serialized) @MainActor
 struct DynamicContainerTests {
        private enum ItemOutputKey: ViewOutputKey {
            typealias Value = String
        }

        private enum ProbeFlag {
            static let marker = AttributeFlags(rawValue: 0x10)
        }

        private struct ConstRule<Value>: Rule {
            let constant: Value

            var value: Value {
                constant
            }
        }

        private struct StringifyIntRule: Rule {
            let source: Attribute<Int>

            var value: String {
                "\(source.value)"
            }
        }

        private struct DriverRule: StatefulRule {
            typealias Value = Int

            let idsInput: Attribute<[Int]>
            let ruleContainer: DynamicContainer<Int>

            mutating func updateValue() {
                let currentIDs = idsInput.value
                ruleContainer.update(ids: currentIDs, removal: .immediate)
                value = ruleContainer.items.count
            }
        }

        @Test func step1CreationBuildsChildSubgraphsAndOwnedOutputsAndRestoresCurrentSubgraph() {
            let sharedGraph = Graph()
            let outerSubgraph = Subgraph(graph: sharedGraph)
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
                let rule = Attribute(ConstRule(constant: "item:\(id)"))
                rule.setFlags(ProbeFlag.marker.rawValue)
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
                #expect((item.subgraph).isValid)
                #expect(item.subgraph != parent)
                #expect(GraphHostTests.isAncestor(parent, of: item.subgraph))
                #expect(item.subgraph.graph === parent.graph)
                // Each item's rule was created inside item.subgraph.
                var foundMarked = false
                item.subgraph.forEach(ProbeFlag.marker) { _ in foundMarked = true }
                #expect(foundMarked)
                let rule = try! #require(item.outputs[ItemOutputKey.self])
                #expect(rule.value == "item:\(item.id)")
            }
        }

        @Test func step2IdentityReorderingAndImmediateRemovalReturnToBaseAndHandleTwentyThousandItems() {
            let sharedGraph = Graph()
            let host = GraphHost(sharedGraph: sharedGraph)
            let parent = host.data.rootSubgraph
            let rootInputs = ViewInputs(base: GraphInputs(host: host), owner: parent)

            let baseNodes = sharedGraph.nodeCount
            let baseSubgraphs = sharedGraph.liveSubgraphCount

            var makeCalls = 0
            let container = DynamicContainer<String>(
                graph: sharedGraph,
                parent: parent,
                inputs: rootInputs
            ) { id, _ in
                makeCalls += 1
                let rule = Attribute(ConstRule(constant: "item:\(id)"))
                rule.setFlags(GraphHost.willRemoveAndInvalidateFlags.rawValue)
                var outs = ViewOutputs()
                outs[ItemOutputKey.self] = rule
                return outs
            }

            var applied: [(Subgraph, AttributeFlags)] = []
            container.onApply = { sg, flags in
                applied.append((sg, flags))
            }

            // 1. Initial creation of ["a", "b", "c"].
            container.update(ids: ["a", "b", "c"])
            #expect(makeCalls == 3)
            #expect(sharedGraph.nodeCount == baseNodes + 3)
            #expect(sharedGraph.liveSubgraphCount == baseSubgraphs + 3)
            let sgA = container.items[0].subgraph
            let sgB = container.items[1].subgraph
            let sgC = container.items[2].subgraph

            // 2. Reordering to ["c", "a", "b"] keeps the exact same Subgraphs, does not call `make`, and does not change counts.
            container.update(ids: ["c", "a", "b"])
            #expect(makeCalls == 3, "reordering must not call make")
            #expect(container.items.map(\.id) == ["c", "a", "b"])
            #expect(container.items.map(\.subgraph) == [sgC, sgA, sgB])
            #expect(sharedGraph.nodeCount == baseNodes + 3)
            #expect(sharedGraph.liveSubgraphCount == baseSubgraphs + 3)
            #expect(applied.isEmpty)

            // 3. Immediate removal of "b" and "c" via update(["a"]): traces onApply with 0x6 for b and c, invalidates them.
            container.update(ids: ["a"], removal: .immediate)
            #expect(makeCalls == 3)
            #expect(container.items.map(\.id) == ["a"])
            #expect(container.items[0].subgraph == sgA)
            #expect((sgA).isValid)
            #expect(!(sgB).isValid)
            #expect(!(sgC).isValid)
            #expect(sharedGraph.nodeCount == baseNodes + 1)
            #expect(sharedGraph.liveSubgraphCount == baseSubgraphs + 1)
            #expect(applied.count == 2)
            #expect(Set(applied.map(\.0)) == Set([sgB, sgC]))
            #expect(applied.allSatisfy { $0.1 == GraphHost.willRemoveAndInvalidateFlags })
            applied.removeAll()

            // 4. Immediate removal of all remaining items via update([]): nodeCount and liveSubgraphCount return to base.
            container.update(ids: [], removal: .immediate)
            #expect(container.items.isEmpty)
            #expect(!(sgA).isValid)
            #expect(sharedGraph.nodeCount == baseNodes)
            #expect(sharedGraph.liveSubgraphCount == baseSubgraphs)
            #expect(applied.count == 1 && applied[0].0 == sgA && applied[0].1 == GraphHost.willRemoveAndInvalidateFlags)

            // 5. 20,000 keys created and removed iteratively without recursion (AGENTS.md §2.1).
            var bulkMakeCalls = 0
            let bulkContainer = DynamicContainer<Int>(
                graph: sharedGraph,
                parent: parent,
                inputs: rootInputs
            ) { id, _ in
                bulkMakeCalls += 1
                let rule = Attribute(ConstRule(constant: id + 1))
                var outs = ViewOutputs()
                outs[ItemOutputKey.self] = Attribute(StringifyIntRule(source: rule))
                return outs
            }
            let twentyThousand = Array(0..<20_000)
            bulkContainer.update(ids: twentyThousand)
            #expect(bulkMakeCalls == 20_000)
            #expect(bulkContainer.items.count == 20_000)
            #expect(sharedGraph.nodeCount == baseNodes + 40_000)
            #expect(sharedGraph.liveSubgraphCount == baseSubgraphs + 20_000)

            bulkContainer.update(ids: [])
            #expect(bulkContainer.items.isEmpty)
            #expect(sharedGraph.nodeCount == baseNodes)
            #expect(sharedGraph.liveSubgraphCount == baseSubgraphs)
        }

        @Test func step3DeferredRemovalReinsertionFinishRemovalDestroyParentObserverAndRuleEvaluation() {
            let sharedGraph = Graph()
            let host = GraphHost(sharedGraph: sharedGraph)
            let parent = host.data.rootSubgraph
            let rootInputs = ViewInputs(base: GraphInputs(host: host), owner: parent)

            let baseNodes = sharedGraph.nodeCount
            let baseSubgraphs = sharedGraph.liveSubgraphCount

            var makeCalls = 0
            let container = DynamicContainer<String>(
                graph: sharedGraph,
                parent: parent,
                inputs: rootInputs
            ) { id, _ in
                makeCalls += 1
                let rule = Attribute(ConstRule(constant: "item:\(id)"))
                rule.setFlags(GraphHost.willRemoveAndInvalidateFlags.rawValue)
                var outs = ViewOutputs()
                outs[ItemOutputKey.self] = rule
                return outs
            }

            var applied: [(Subgraph, AttributeFlags)] = []
            container.onApply = { sg, flags in
                applied.append((sg, flags))
            }

            // 1. Create ["a", "b", "c"], then remove all with .deferred:
            // removedItems.count == 3, isValid == true, isAncestor(parent, of:) == false, trace 0x2 (removableFlag).
            container.update(ids: ["a", "b", "c"])
            let sgA = container.items[0].subgraph
            let sgB = container.items[1].subgraph
            let sgC = container.items[2].subgraph
            #expect(makeCalls == 3)

            container.update(ids: [], removal: .deferred)
            #expect(container.items.isEmpty)
            #expect(container.removedItems.count == 3)
            #expect(container.removedItems.map(\.id) == ["a", "b", "c"])
            #expect(container.removedItems.allSatisfy { $0.phase == .removed })
            for sg in [sgA, sgB, sgC] {
                #expect((sg).isValid)
                #expect(!GraphHostTests.isAncestor(parent, of: sg))
            }
            #expect(sharedGraph.nodeCount == baseNodes + 3)
            #expect(sharedGraph.liveSubgraphCount == baseSubgraphs + 3)
            #expect(applied.count == 3)
            #expect(applied.map(\.0) == [sgA, sgB, sgC])
            #expect(applied.allSatisfy { $0.1 == GraphHost.removableFlag })
            applied.removeAll()

            // 2. update(["b"]) reinserts "b" (same Subgraph, addChild -> isAncestor true, trace 0x2, make not called).
            container.update(ids: ["b"], removal: .deferred)
            #expect(makeCalls == 3, "reinserting from removedItems must not call make")
            #expect(container.items.count == 1)
            #expect(container.items[0].id == "b")
            #expect(container.items[0].subgraph == sgB)
            #expect(container.items[0].phase == .inserted)
            #expect(GraphHostTests.isAncestor(parent, of: sgB))
            #expect(container.removedItems.map(\.id) == ["a", "c"])
            #expect(applied.count == 1 && applied[0].0 == sgB && applied[0].1 == GraphHost.removableFlag)
            applied.removeAll()

            // 3. finishRemoval("a") runs 0x6 and invalidates sgA.
            container.finishRemoval("a")
            #expect(!(sgA).isValid)
            #expect(container.removedItems.map(\.id) == ["c"])
            #expect(sharedGraph.nodeCount == baseNodes + 2)
            #expect(sharedGraph.liveSubgraphCount == baseSubgraphs + 2)
            #expect(applied.count == 1 && applied[0].0 == sgA && applied[0].1 == GraphHost.willRemoveAndInvalidateFlags)
            applied.removeAll()

            // 4. destroy() invalidates both inserted ("b") and remaining removed ("c") items, returning counts to base.
            container.destroy()
            #expect(container.items.isEmpty)
            #expect(container.removedItems.isEmpty)
            #expect(!(sgB).isValid)
            #expect(!(sgC).isValid)
            #expect(sharedGraph.nodeCount == baseNodes)
            #expect(sharedGraph.liveSubgraphCount == baseSubgraphs)

            // 5. Variant: invalidating the parent subgraph when deferred removed items are pending frees them via the
            // parent's observer so nothing leaks (Decision 1 / DISENO-C4 §4, §7.3).
            let parentGraph = parent.graph
            let subParent = Subgraph(graph: parentGraph)
            if parent != parentGraph.rootSubgraph {
                parent.addChild(subParent)
            }
            let subInputs = ViewInputs(base: GraphInputs(host: host), owner: subParent)
            let baseBeforeSub = sharedGraph.nodeCount
            let baseSgBeforeSub = sharedGraph.liveSubgraphCount // includes subParent

            let subContainer = DynamicContainer<Int>(
                graph: sharedGraph,
                parent: subParent,
                inputs: subInputs
            ) { id, _ in
                let r = Attribute(ConstRule(constant: id * 10))
                var outs = ViewOutputs()
                outs[ItemOutputKey.self] = Attribute(StringifyIntRule(source: r))
                return outs
            }
            subContainer.update(ids: [1, 2, 3])
            // Detach 1 and 2 as deferred removed, leave 3 inserted.
            subContainer.update(ids: [3], removal: .deferred)
            #expect(subContainer.items.count == 1 && subContainer.removedItems.count == 2)
            let orphan1 = subContainer.removedItems[0].subgraph
            let orphan2 = subContainer.removedItems[1].subgraph
            #expect(!GraphHostTests.isAncestor(subParent, of: orphan1))
            #expect(!GraphHostTests.isAncestor(subParent, of: orphan2))

            // Invalidate subParent WITHOUT calling subContainer.destroy(): observer must invalidate orphan1 & orphan2.
            (subParent).invalidate()
            #expect(!(subParent).isValid)
            #expect(!(orphan1).isValid)
            #expect(!(orphan2).isValid)
            #expect(sharedGraph.nodeCount == baseBeforeSub)
            #expect(sharedGraph.liveSubgraphCount == baseSgBeforeSub - 1)

            // 6. Removal requested from inside a StatefulRule evaluation: deferred invalidations flush when the
            // update ends, returning nodeCount and liveSubgraphCount to base (DISENO-C4 §4, §7.3).
            let ruleContainer = DynamicContainer<Int>(
                graph: sharedGraph,
                parent: parent,
                inputs: rootInputs
            ) { id, _ in
                let r = Attribute(ConstRule(constant: "ruleItem:\(id)"))
                var outs = ViewOutputs()
                outs[ItemOutputKey.self] = r
                return outs
            }
            let idsInput: Attribute<[Int]> = GraphHost.inScope(of: parent, in: sharedGraph) {
                Attribute(value: [10, 20, 30])
            }
            let driverRule: Attribute<Int> = GraphHost.inScope(of: parent, in: sharedGraph) {
                Attribute(DriverRule(idsInput: idsInput, ruleContainer: ruleContainer))
            }
            let baseWithDriver = baseNodes + 2 // idsInput + driverRule

            #expect(driverRule.value == 3)
            #expect(sharedGraph.nodeCount == baseWithDriver + 3)
            #expect(sharedGraph.liveSubgraphCount == baseSubgraphs + 3)

            idsInput.value = []
            #expect(driverRule.value == 0)
            // Native 15.8.3 flushes deferred subgraph invalidations when an update pass ends, not on a bare read.
            parent.update(flags: .all)
            #expect(sharedGraph.nodeCount == baseWithDriver)
            #expect(sharedGraph.liveSubgraphCount == baseSubgraphs)
        }
    }
}
