import AtomicGraph
#if canImport(Combine)
@_exported import Combine
#endif

/// Makes the view that reads an observable object be computed again when the object says it changes.
///
/// Changes have to be published on the thread that renders, as in SwiftUI. Without Combine nothing is followed.
final class ObjectWatch {
    private let revision: StoredLocation<Int>
    private weak var followed: AnyObject?
    private var subscription: Any?
    private var changes = 0

    init(in subgraph: Subgraph, host: GraphHost) {
        let (signal, version): (Attribute<Void>, Attribute<UInt64>) = GraphHost.inScope(of: subgraph, in: host.data.graph) {
            (Attribute(SignalRule()), Attribute(value: 0 as UInt64))
        }
        revision = StoredLocation(initialValue: 0, host: host, signal: WeakAttribute(signal), versionAttr: version)
    }

    private struct SignalRule: Rule {
        static var comparisonMode: ComparisonMode { .equatableAlways }
        var value: Void { () }
    }

    /// Notes that whoever is computing now read the object, and follows its changes.
    func read(_ object: AnyObject) {
        _ = revision.get()
        follow(object)
    }

    func follow(_ object: AnyObject) {
        guard object !== followed else { return }
        followed = object
        subscription = nil
        #if canImport(Combine)
        if let observable = object as? any ObservableObject {
            subscription = subscribe(to: observable)
        }
        #endif
    }

    #if canImport(Combine)
    private func subscribe<Object: ObservableObject>(to object: Object) -> AnyCancellable {
        object.objectWillChange.sink { [weak self] _ in
            guard let self else { return }
            self.changes += 1
            self.revision.set(self.changes)
        }
    }
    #endif
}

/// Turns the properties of an object into bindings, for `$model.name`.
@dynamicMemberLookup
public struct ObjectBindings<ObjectType: AnyObject> {
    let object: ObjectType

    public var wrappedValue: ObjectType { object }

    public subscript<Subject>(dynamicMember keyPath: ReferenceWritableKeyPath<ObjectType, Subject>) -> Binding<Subject> {
        let object = object
        return Binding(get: { object[keyPath: keyPath] }, set: { object[keyPath: keyPath] = $0 })
    }
}
