import Foundation
import Testing
@_spi(Host) import AtomicCore
import AtomicGraph

private struct Waking: DynamicProperty {
    var next = NextViewUpdate()
}

private final class Counter {
    var count = 0
}

/// A body that asks to be worked out again at `date`, as the one of `TimelineView` does.
private struct WakingRule: Rule {
    let model: Waking
    let cache: DynamicPropertyCache.Instance
    let date: Date
    let evaluations: Counter

    var value: Int {
        evaluations.count += 1
        var resolved = model
        cache.update(&resolved)
        resolved.next.at(date)
        return evaluations.count
    }
}

/// A body asks the host for a date, and is worked out again once a frame shows it: SwiftUI's
/// `ViewGraph.nextUpdate.views`.
@Suite("NextViewUpdateTests", .serialized)
@MainActor
struct NextViewUpdateTests {
    @Test func theBodyIsWorkedOutAgainWhenItsDateIsShown() {
        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)
        defer { withExtendedLifetime((graph, host)) {} }
        let subgraph = Subgraph(graph: host.data.context.graph)
        if host.data.rootSubgraph != host.data.context.graph.rootSubgraph {
            host.data.rootSubgraph.addChild(subgraph)
        }
        let model = Waking()
        let cache = DynamicPropertyCache.make(for: model, subgraph: subgraph, host: host)
        let evaluations = Counter()
        let date = Date(timeIntervalSinceNow: 1)
        let output: Attribute<Int> = GraphHost.inScope(of: subgraph, in: graph) {
            Attribute(WakingRule(model: model, cache: cache, date: date, evaluations: evaluations))
        }
        #expect(host.nextUpdate == nil)
        #expect(output.value == 1)
        #expect(host.nextUpdate == date)

        // A frame before the date changes nothing.
        #expect(!host.wakesViews(shownAt: date.addingTimeInterval(-0.01)))
        #expect(host.wakesViews(shownAt: date))
        host.wakeViews(shownAt: date.addingTimeInterval(-0.01))
        #expect(output.value == 1)
        #expect(host.nextUpdate == date)

        // The frame that shows it works the body out again, which asks for its date again.
        host.wakeViews(shownAt: date)
        #expect(output.value == 2)
        #expect(host.nextUpdate == date)
    }

    @Test func theBodySeesTheDateOfTheFrame() {
        let graph = Graph()
        let host = GraphHost(sharedGraph: graph)
        defer { withExtendedLifetime((graph, host)) {} }
        let subgraph = Subgraph(graph: host.data.context.graph)
        var model = Waking()
        let cache = DynamicPropertyCache.make(for: model, subgraph: subgraph, host: host)
        cache.update(&model)
        #expect(abs(model.next.now.timeIntervalSinceNow) < 1)
        let shown = Date(timeIntervalSinceNow: 10)
        host.wakeViews(shownAt: shown)
        #expect(model.next.now == shown)
        // A frame that is already past does not take the body back.
        host.wakeViews(shownAt: Date(timeIntervalSinceNow: -10))
        #expect(abs(model.next.now.timeIntervalSinceNow) < 1)
    }

    @Test func nothingIsAskedForWithoutAHost() {
        let next = NextViewUpdate()
        next.at(Date())
    }
}
