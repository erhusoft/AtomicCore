import AtomicGraph
#if canImport(Observation)
import Observation
#endif

/// Computes a body again when something it read from an `@Observable` object changes.
///
/// Changes have to be made on the thread that renders. Observation needs macOS 14; before it nothing is followed.
final class BodyObservation: @unchecked Sendable {
    private weak var host: GraphHost?
    private let thread: HostThread?
    private var invalidate: (() -> Void)?
    /// Whether an `@Observable` object changed since the body was computed.
    private(set) var hasChanged = false
    /// How the dynamic properties were the last time that what changed was asked for.
    var marks: [Any?]?

    init(host: GraphHost?) {
        self.host = host
        thread = host?.thread
    }

    /// Names the attribute that holds the body, once it exists.
    func attach<Value>(_ attribute: Attribute<Value>) {
        let weak = WeakAttribute(attribute)
        invalidate = { weak.attribute?.invalidateValue() }
    }

    /// Computes the body of what is in `source`, which has `properties`.
    func track<T, Source>(
        _ source: Attribute<Source>, _ properties: DynamicPropertyCache.Instance?, _ body: () -> T
    ) -> T {
        let outer = BodyInspection.current
        BodyInspection.current = BodyInspection(source: source, properties: properties, observation: self)
        defer {
            BodyInspection.current = outer
            hasChanged = false
        }
        return track(body)
    }

    func track<T>(_ body: () -> T) -> T {
        #if canImport(Observation)
        if #available(macOS 14, *) {
            return withObservationTracking(body, onChange: { [weak self] in self?.changed() })
        }
        #endif
        return body()
    }

    /// Called just before the change is made, so the body is only invalidated at the next render.
    private func changed() {
        thread?.run { [weak self] in
            guard let self else { return }
            hasChanged = true
            guard let invalidate, let host else { return }
            host.enqueueWrite(ClosureGraphMutation { _ in invalidate() }, isAboutToHappen: true)
        }
    }
}
