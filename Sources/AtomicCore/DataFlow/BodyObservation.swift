import AtomicGraph
#if canImport(Observation)
import Observation
#endif

/// Computes a body again when something it read from an `@Observable` object changes.
///
/// Changes have to be made on the thread that renders. Observation needs macOS 14; before it nothing is followed.
final class BodyObservation: @unchecked Sendable {
    private weak var host: GraphHost?
    private var invalidate: (() -> Void)?

    init(host: GraphHost?) {
        self.host = host
    }

    /// Names the attribute that holds the body, once it exists.
    func attach<Value>(_ attribute: Attribute<Value>) {
        let weak = WeakAttribute(attribute)
        invalidate = { weak.attribute?.invalidateValue() }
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
        guard let invalidate, let host else { return }
        host.enqueueWrite(ClosureGraphMutation { _ in invalidate() }, isAboutToHappen: true)
    }
}
