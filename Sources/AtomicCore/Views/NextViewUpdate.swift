import Foundation
import AtomicGraph

/// Asks for the body it is a property of to be worked out again once a date is shown: what SwiftUI's `TimelineView`
/// does with `ViewGraph.nextUpdate.views.at(_:)`. The hosting view draws the frame that shows that date, at the refresh
/// of the screen, instead of the body sleeping until then.
@_spi(Host) public struct NextViewUpdate: DynamicProperty, _DynamicPropertyBox {
    private final class Storage {
        weak var host: GraphHost?
        var tick: WeakAttribute<UInt64>?
    }

    private var storage: Storage?

    public init() {}

    /// When the frame being worked out will be shown: what a body that goes by time shows. Later than `Date()` when
    /// the hosting view draws at the refresh of the screen, as the frame is shown at the next one.
    public var now: Date {
        let now = Date()
        guard let frameDate = storage?.host?.frameDate else { return now }
        return max(now, frameDate)
    }

    /// Works out the body again once the frame shown at `date` comes. Call it in the body: it depends on it.
    public func at(_ date: Date) {
        guard let storage, let host = storage.host, let tick = storage.tick, let attribute = tick.attribute else { return }
        _ = attribute.value
        host.wake(tick, at: date)
    }

    mutating func _detachStorage() {
        storage = nil
    }

    mutating func _makeProperty(in subgraph: Subgraph, host: GraphHost) {
        let storage = self.storage ?? Storage()
        self.storage = storage
        guard storage.tick == nil else { return }
        storage.host = host
        let tick = GraphHost.inScope(of: subgraph, in: host.data.graph) { Attribute(value: 0 as UInt64) }
        storage.tick = WeakAttribute(tick)
    }

    mutating func _updateProperty(from cached: Any) {
        if let cached = cached as? NextViewUpdate {
            storage = cached.storage
        }
    }
}
