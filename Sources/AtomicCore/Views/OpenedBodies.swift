import AtomicGraph

/// The type of a view that may stand for several views, such as a tuple or a `ForEach`.
public protocol _SplittingView {
    /// Whether values of the type stand for several views.
    nonisolated static var _splits: Bool { get }
}

extension TupleView: _SplittingView {
    nonisolated public static var _splits: Bool { true }
}

extension ForEach: _SplittingView where Content: View {
    nonisolated public static var _splits: Bool { true }
}

extension Group: _SplittingView where Content: View {
    nonisolated public static var _splits: Bool { _viewSplits(Content.self) }
}

extension Optional: _SplittingView where Wrapped: View {
    nonisolated public static var _splits: Bool { _viewSplits(Wrapped.self) }
}

extension _ConditionalContent: _SplittingView where TrueContent: View, FalseContent: View {
    nonisolated public static var _splits: Bool { _viewSplits(TrueContent.self) || _viewSplits(FalseContent.self) }
}

extension ModifiedContent: _SplittingView where Content: View, Modifier: ViewModifier {
    nonisolated public static var _splits: Bool { _viewSplits(Content.self) }
}

private nonisolated(unsafe) var knownSplits: [ObjectIdentifier: Bool] = [:]

/// Whether views of `type` stand for several views, themselves or through the body of a view of the app.
public func _viewSplits(_ type: any View.Type) -> Bool {
    let key = ObjectIdentifier(type)
    if let known = knownSplits[key] { return known }
    // A view whose body holds itself does not go round for ever.
    knownSplits[key] = false
    let splits = if let splitting = type as? any _SplittingView.Type {
        splitting._splits
    } else if type is any _SectionProducing.Type {
        true
    } else {
        bodySplits(type)
    }
    knownSplits[key] = splits
    return splits
}

private func bodySplits<V: View>(_ type: V.Type) -> Bool {
    V.Body.self != Never.self && _viewSplits(V.Body.self)
}

/// A modifier that does one thing for the view it is on, such as presenting a sheet. On content that stands for
/// several views it goes on the first of them; any other modifier goes on each.
public protocol _AppliedOnce {}

/// A modified view whose content may stand for several.
public protocol _ModifiedSplit {
    /// The view without the modifier, when it stands for several.
    var _splitContent: (any View)? { get }
    /// Whether the modifier goes only on the first of the views.
    var _appliesOnce: Bool { get }
    /// `view` with the modifier.
    func _modify(_ view: any View) -> any View
}

extension ModifiedContent: _ModifiedSplit where Content: View, Modifier: ViewModifier {
    public var _splitContent: (any View)? { _viewSplits(Content.self) ? content : nil }

    public var _appliesOnce: Bool { modifier is any _AppliedOnce }

    public func _modify(_ view: any View) -> any View {
        func open<V: View>(_ view: V) -> any View { view.modifier(modifier) }
        return open(view)
    }
}

/// Reads the bodies of the views of the app that a container finds in its content, such as one that holds a few
/// sections of a form. Each keeps the state it has while it is there.
final class BodyOpener {
    private struct Place: Hashable {
        let type: ObjectIdentifier
        let path: [AnyHashable]
    }

    private final class Opened {
        let subgraph: Subgraph
        let properties: DynamicPropertyCache.Instance
        var isUsed = true

        init(subgraph: Subgraph, properties: DynamicPropertyCache.Instance) {
            self.subgraph = subgraph
            self.properties = properties
        }
    }

    /// The one of the body being evaluated.
    nonisolated(unsafe) static var current: BodyOpener?

    private weak var host: GraphHost?
    private let owner: Subgraph
    private let environment: Attribute<EnvironmentValues>?
    private let memory: RowMemory?
    private var opened: [Place: Opened] = [:]
    /// How many values of each type were connected in this evaluation.
    private var connections: [ObjectIdentifier: Int] = [:]

    init(host: GraphHost, owner: Subgraph, environment: Attribute<EnvironmentValues>?, memory: RowMemory?) {
        self.memory = memory
        self.host = host
        self.owner = owner
        self.environment = environment
    }

    /// The body of `view`, which is found at `path`.
    func body<V: View>(of view: V, at path: [AnyHashable]) -> (any View)? {
        guard let host else { return nil }
        nonisolated(unsafe) let view = connected(view, at: path, in: host)
        nonisolated(unsafe) var body: (any View)?
        MainActor.assumeIsolated { body = view.body }
        return body
    }

    /// `value` with the state it keeps among the values of its type.
    func connected<Value>(_ value: Value) -> Value {
        guard let host else { return value }
        let place = connections[ObjectIdentifier(Value.self), default: 0]
        connections[ObjectIdentifier(Value.self)] = place + 1
        return connected(value, at: [place], in: host)
    }

    private func connected<Value>(_ value: Value, at path: [AnyHashable], in host: GraphHost) -> Value {
        let place = Place(type: ObjectIdentifier(Value.self), path: path)
        let found: Opened
        if let known = opened[place] {
            found = known
        } else {
            let child = Subgraph(graph: owner.graph)
            if owner != owner.graph.rootSubgraph { owner.addChild(child) }
            found = Opened(subgraph: child, properties: GraphHost.inScope(of: child, in: owner.graph) {
                DynamicPropertyCache.make(for: value, subgraph: child, host: host, environment: environment, place: nil, memory: memory)
            })
            opened[place] = found
        }
        found.isUsed = true
        var connected = value
        found.properties.update(&connected)
        return connected
    }

    /// Puts this one at hand, before a body is evaluated. Returns the one that was.
    func begin() -> BodyOpener? {
        let outer = Self.current
        Self.current = self
        connections = [:]
        for view in opened.values { view.isUsed = false }
        return outer
    }

    /// Leaves the one that was at hand, and forgets the views that were not found any more.
    func end(outer: BodyOpener?) {
        Self.current = outer
        for (place, view) in opened where !view.isUsed {
            if view.subgraph.isValid { view.subgraph.invalidate() }
            opened[place] = nil
        }
    }
}

/// `value` with its state, environment and the like, when it is of a type of the app that is not a view, such as its
/// own commands. It keeps them while it is found again each time the view that reads its body is evaluated, which has to
/// be now.
@_spi(Host) public func _connected<Value>(_ value: Value) -> Value {
    BodyOpener.current?.connected(value) ?? value
}

/// The body of a view of the app that stands for several views, found at `path` of what a container holds. It can
/// only be read while the body of the container is evaluated.
public func _openedBody(of view: any View, at path: [AnyHashable]) -> (any View)? {
    guard !(view is any _SplittingView), !(view is any _SectionProducing), _viewSplits(type(of: view)),
          let opener = BodyOpener.current else { return nil }
    return opener.body(of: view, at: path)
}
