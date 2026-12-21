import Testing
@_spi(Host) import AtomicCore
import AtomicGraph

@Suite("LayoutTests")
@MainActor
struct LayoutTests {
    final class Counter { var value = 0 }

    @Test
    func step1ComputerEqualityUsesEngineIdentityAndGeneration() {
        let engine = LayoutEngineBox { _ in LayoutSize(width: 1, height: 1) }
        let other = LayoutEngineBox { _ in LayoutSize(width: 1, height: 1) }
        let first = LayoutComputer(engine: engine, generation: 0)

        #expect(first == LayoutComputer(engine: engine, generation: 0))
        #expect(first != LayoutComputer(engine: engine, generation: 1))
        #expect(first != LayoutComputer(engine: other, generation: 0))

        #expect(LayoutComputerGate.shouldWrite(old: first, new: first) == false)
        #expect(LayoutComputerGate.shouldWrite(old: first, new: LayoutComputer(engine: engine, generation: 1)) == true)
    }

    @Test
    func step2SizeCacheKeysAreExactProposals() {
        let counter = Counter()
        let engine = LayoutEngineBox { _ in
            counter.value += 1
            return LayoutSize(width: 2, height: 2)
        }
        let p = ProposedLayoutSize(width: 0.3, height: nil)

        _ = engine.size(p)
        _ = engine.size(p)
        #expect(counter.value == 1)

        _ = engine.size(ProposedLayoutSize(width: 0.1 + 0.2, height: nil))
        #expect(counter.value == 2)

        _ = engine.size(ProposedLayoutSize(width: nil, height: nil))
        #expect(counter.value == 3)
    }

    @Test
    func step2SizeCacheKeepsThreeEntriesFirstInFirstOut() {
        let counter = Counter()
        let engine = LayoutEngineBox { _ in
            counter.value += 1
            return LayoutSize(width: 0, height: 0)
        }
        for width in [1.0, 2.0, 3.0, 4.0] {
            _ = engine.size(ProposedLayoutSize(width: width, height: nil))
        }
        #expect(counter.value == 4)
        _ = engine.size(ProposedLayoutSize(width: 1.0, height: nil))
        #expect(counter.value == 5)
        _ = engine.size(ProposedLayoutSize(width: 4.0, height: nil))
        #expect(counter.value == 5)
    }

    @Test
    func step3ReplacingTheEngineStartsWithAnEmptyCache() {
        let counter = Counter()
        let first = LayoutEngineBox { _ in
            counter.value += 1
            return LayoutSize(width: 1, height: 1)
        }
        let p = ProposedLayoutSize(width: 5, height: 5)
        _ = first.size(p)
        _ = first.size(p)
        #expect(counter.value == 1)

        let replaced = LayoutEngineBox { _ in
            counter.value += 1
            return LayoutSize(width: 1, height: 1)
        }
        _ = replaced.size(p)
        #expect(counter.value == 2)
    }

    @Test
    func step3InPlaceMutationKeepsTheEngineButNeverServesStaleSizes() {
        let engine = LayoutEngineBox { _ in LayoutSize(width: 1, height: 1) }
        let p = ProposedLayoutSize(width: 5, height: 5)
        #expect(engine.size(p).width == 1)

        engine.replaceMeasure { _ in LayoutSize(width: 9, height: 9) }
        #expect(engine.size(p).width == 9)
    }

    @Test
    func step4ProxyReadsTheChildWithAnExplicitReaderAndRerunsWhenItChanges() {
        let graph = Graph()
        defer { withExtendedLifetime(graph) {} }
        let small = LayoutEngineBox { _ in LayoutSize(width: 10, height: 10) }
        let large = LayoutEngineBox { _ in LayoutSize(width: 40, height: 40) }
        let child = graph.rootSubgraph.apply {
            Attribute(value: LayoutComputer(engine: small, generation: 0))
        }

        final class Holder { var reader: AnyAttribute? }
        struct WidthRule: Rule {
            let graph: Graph
            let child: Attribute<LayoutComputer>
            let holder: Holder
            let runs: Counter
            var value: Double {
                runs.value += 1
                let proxy = LayoutProxy(graph: graph, child: child, reader: holder.reader!)
                return proxy.size(in: ProposedLayoutSize(width: nil, height: nil)).width
            }
        }
        let holder = Holder()
        let runs = Counter()
        let parent = graph.rootSubgraph.apply {
            Attribute(WidthRule(graph: graph, child: child, holder: holder, runs: runs))
        }
        holder.reader = parent.erased

        #expect(parent.value == 10)
        #expect(runs.value == 1)

        child.value = LayoutComputer(engine: large, generation: 0)
        #expect(parent.value == 40)
        #expect(runs.value == 2)
    }

    @Test
    func step5MeasurerReadsTheRootOutsideAnyRule() {
        let graph = Graph()
        defer { withExtendedLifetime(graph) {} }
        let first = LayoutEngineBox { _ in LayoutSize(width: 3, height: 3) }
        let second = LayoutEngineBox { _ in LayoutSize(width: 7, height: 7) }
        let root = graph.rootSubgraph.apply {
            Attribute(value: LayoutComputer(engine: first, generation: 0))
        }

        let proposal = ProposedLayoutSize(width: 100, height: 100)
        #expect(SizeThatFitsMeasurer.measure(root: root, in: graph, proposal: proposal).width == 3)

        root.value = LayoutComputer(engine: second, generation: 0)
        #expect(SizeThatFitsMeasurer.measure(root: root, in: graph, proposal: proposal).width == 7)
    }

    @Test
    func step6TwentyThousandChildrenAreMeasuredWithoutRecursion() {
        let graph = Graph()
        defer { withExtendedLifetime(graph) {} }
        let engine = LayoutEngineBox { _ in LayoutSize(width: 1, height: 1) }
        let children: [Attribute<LayoutComputer>] = graph.rootSubgraph.apply {
            var list: [Attribute<LayoutComputer>] = []
            list.reserveCapacity(20_000)
            for _ in 0..<20_000 {
                list.append(Attribute(value: LayoutComputer(engine: engine, generation: 0)))
            }
            return list
        }

        final class Holder { var reader: AnyAttribute? }
        struct TotalWidthRule: Rule {
            let graph: Graph
            let children: [Attribute<LayoutComputer>]
            let holder: Holder
            var value: Double {
                var sum = 0.0
                for child in children {
                    let proxy = LayoutProxy(graph: graph, child: child, reader: holder.reader!)
                    sum += proxy.size(in: ProposedLayoutSize(width: nil, height: nil)).width
                }
                return sum
            }
        }
        let holder = Holder()
        let total = graph.rootSubgraph.apply {
            Attribute(TotalWidthRule(graph: graph, children: children, holder: holder))
        }
        holder.reader = total.erased
        #expect(total.value == 20_000)
    }
}
