import Testing
@_spi(Host) import SAGCore
import SwiftAttributeGraph

@Suite("PreferenceTests")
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
        let first = graph.makeInput("1")
        let third = graph.makeInput("3")
        let combiner = graph.makeRule(
            PreferenceCombiner<Joined>(attributes: [WeakAttribute(first), WeakAttribute(), WeakAttribute(third)])
        )
        #expect(graph.value(of: combiner) == "13")
    }

    @Test
    func step2CombinerWithNoLiveChildrenReturnsDefault() {
        let graph = Graph()
        let combiner = graph.makeRule(PreferenceCombiner<Sum>(attributes: [WeakAttribute(), WeakAttribute()]))
        #expect(graph.value(of: combiner) == 0)
    }

    @Test
    func step3BridgeAddingAChildInvalidatesOnceAndUpdatesTheValue() {
        let graph = Graph()
        let child = graph.makeInput(4)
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
        var children: [WeakAttribute<Int>] = []
        children.reserveCapacity(20_000)
        for _ in 0..<20_000 {
            children.append(WeakAttribute(graph.makeInput(1)))
        }
        let combiner = graph.makeRule(PreferenceCombiner<Sum>(attributes: children))
        #expect(graph.value(of: combiner) == 20_000)
    }
}
