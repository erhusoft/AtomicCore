import Testing
@_spi(Host) import AtomicCore
import AtomicGraph

@Suite("PreferenceTests")
@MainActor
struct PreferenceTests {
    enum Sum: PreferenceKey {
        static var defaultValue: Int { 0 }
        static func reduce(value: inout Int, nextValue: () -> Int) { value += nextValue() }
    }

    enum Joined: PreferenceKey {
        static var defaultValue: String { "" }
        static func reduce(value: inout String, nextValue: () -> String) { value += nextValue() }
    }

    @Test
    func step1KeysAreOrderedAndCompareByContent() {
        var keys = PreferenceKeys()
        keys.add(Sum.self)
        keys.add(Joined.self)
        keys.add(Sum.self)
        #expect(keys.count == 2)
        #expect(keys.contains(Sum.self))
        #expect(keys.contains(Joined.self))

        var other = PreferenceKeys()
        other.add(Sum.self)
        other.add(Joined.self)
        #expect(keys == other)

        keys.remove(Sum.self)
        #expect(keys.contains(Sum.self) == false)
        #expect(keys != other)
    }

    @Test
    func step2CombinerFoldsInArrayOrderAndSkipsDeadChildren() {
        let graph = Graph()
        defer { withExtendedLifetime(graph) {} }
        let deadSubgraph = Subgraph(graph: graph)
        let dead = deadSubgraph.apply { Attribute(value: "2") }
        let weakDead = WeakAttribute(dead)
        deadSubgraph.invalidate()
        let combiner = graph.rootSubgraph.apply {
            let first = Attribute(value: "1")
            let third = Attribute(value: "3")
            return Attribute(
                PreferenceCombiner<Joined>(attributes: [WeakAttribute(first), weakDead, WeakAttribute(third)])
            )
        }
        #expect(combiner.value == "13")
    }

    @Test
    func step2CombinerWithNoLiveChildrenReturnsDefault() {
        let graph = Graph()
        defer { withExtendedLifetime(graph) {} }
        let deadSubgraph = Subgraph(graph: graph)
        let dead1 = deadSubgraph.apply { Attribute(value: 10) }
        let dead2 = deadSubgraph.apply { Attribute(value: 20) }
        let weak1 = WeakAttribute(dead1)
        let weak2 = WeakAttribute(dead2)
        deadSubgraph.invalidate()
        let combiner = graph.rootSubgraph.apply {
            Attribute(PreferenceCombiner<Sum>(attributes: [weak1, weak2]))
        }
        #expect(combiner.value == 0)
    }

    @Test
    func step3BridgeAddingAChildInvalidatesOnceAndUpdatesTheValue() {
        let graph = Graph()
        defer { withExtendedLifetime(graph) {} }
        let child = graph.rootSubgraph.apply { Attribute(value: 4) }
        var invalidations = 0
        let bridge = PreferenceBridge<Sum>(graph: graph) { invalidations += 1 }
        #expect(bridge.value == 0)
        bridge.addChild(child)
        #expect(invalidations == 1)
        #expect(bridge.value == 4)
        bridge.removeChild(child)
        #expect(invalidations == 2)
        #expect(bridge.value == 0)
    }

    @Test
    func step4SeedCutAndChangeGateUseEqualityNotIdentity() {
        #expect(PreferenceSeedCut.changed(from: VersionSeed(value: 7), to: VersionSeed(value: 7)) == false)
        #expect(PreferenceSeedCut.changed(from: VersionSeed(value: 7), to: VersionSeed(value: 8)) == true)
        #expect(PreferenceChangeGate.shouldEnqueue(old: 2.0, new: 2.0) == false)
        #expect(PreferenceChangeGate.shouldEnqueue(old: 2.0, new: 3.0) == true)
    }

    @Test
    func step6TwentyThousandChildrenCombineWithoutRecursion() {
        let graph = Graph()
        defer { withExtendedLifetime(graph) {} }
        let combiner = graph.rootSubgraph.apply {
            var children: [WeakAttribute<Int>] = []
            children.reserveCapacity(20_000)
            for _ in 0..<20_000 {
                children.append(WeakAttribute(Attribute(value: 1)))
            }
            return Attribute(PreferenceCombiner<Sum>(attributes: children))
        }
        #expect(combiner.value == 20_000)
    }
}
