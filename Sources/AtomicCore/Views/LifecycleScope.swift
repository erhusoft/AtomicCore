import AtomicGraph

/// The place of a branch or a `ForEach` among the elements of its container, for the elements it makes with it.
final class LifecycleSlot {
    let around: LifecycleSlot?
    let serial: Int

    init(around: LifecycleSlot?, serial: Int) {
        self.around = around
        self.serial = serial
    }

    var path: [Int] { (around?.path ?? []) + [serial] }
}

/// When something was made, among the rest of its part of the tree. What is made later is told first.
struct LifecycleOrder: Comparable {
    /// Set for the elements that are made at once with their container, which are in the order they are written.
    var slot: LifecycleSlot?
    var major: Int
    var minor = 0

    static func < (one: LifecycleOrder, other: LifecycleOrder) -> Bool {
        if one.slot === other.slot { return (one.major, one.minor) < (other.major, other.minor) }
        return one.path.lexicographicallyPrecedes(other.path)
    }

    static func == (one: LifecycleOrder, other: LifecycleOrder) -> Bool { one.path == other.path }

    private var path: [Int] { (slot?.path ?? []) + [major, minor] }
}

/// A slot in a dynamic container's removal-order list, mirroring how SwiftUI's `DynamicViewList`/`ForEachState` and
/// `DynamicContainerInfo` attach and detach child subgraphs under the same parent with swap-with-last removal
/// [O: AtomicUI/Probes, `closing`, `transitions`].
final class RemovalSlot {
    weak var group: RemovalGroup?
    var index = -1
}

/// Collects the initial source and item slots of one varying child in a tuple during the first render pass.
final class InitialVaryingBox {
    enum Entry {
        case single(RemovalSlot)
        case varying(InitialVaryingBox)
    }

    var sources: [RemovalSlot] = []
    var entries: [Entry] = []

    func appendSources(to group: RemovalGroup) {
        for source in sources { group.add(source) }
        for entry in entries {
            if case .varying(let child) = entry { child.appendSources(to: group) }
        }
    }

    func appendItems(to group: RemovalGroup) {
        for entry in entries {
            switch entry {
            case .single(let slot): group.add(slot)
            case .varying(let child): child.appendItems(to: group)
            }
        }
    }
}

/// Maintains the swap-with-last child slot array of a dynamic container for `onDisappear` ordering
/// [O: AtomicUI/Probes, `closing`, `transitions`].
final class RemovalGroup {
    private weak var host: GraphHost?
    private var slots: [RemovalSlot] = []
    private var isMounted = true
    private var hasPendingFlush = false
    private var initialEntries: [InitialVaryingBox.Entry] = []
    private var deferredAdds: [RemovalSlot] = []
    private var deferredRemoves: [RemovalSlot] = []

    init(host: GraphHost?) {
        self.host = host
    }

    /// Starts collecting initial slots for a tuple with varying children so branch sources precede items once the
    /// first render pass evaluates them.
    func beginTupleMount() {
        guard isMounted, slots.isEmpty, initialEntries.isEmpty else { return }
        isMounted = false
        scheduleFlush()
    }

    func addInitialStatic(_ slot: RemovalSlot, in box: InitialVaryingBox? = nil) {
        if let box {
            box.entries.append(.single(slot))
        } else if isMounted {
            add(slot)
        } else {
            initialEntries.append(.single(slot))
        }
    }

    func reserveInitialVarying(in box: InitialVaryingBox? = nil) -> InitialVaryingBox {
        let child = InitialVaryingBox()
        if let box {
            box.entries.append(.varying(child))
        } else {
            initialEntries.append(.varying(child))
        }
        return child
    }

    func add(_ slot: RemovalSlot) {
        guard slot.group !== self || slot.index < 0 else { return }
        slot.group = self
        slot.index = slots.count
        slots.append(slot)
    }

    func remove(_ slot: RemovalSlot) {
        guard slot.group === self else { return }
        let idx = slot.index
        guard idx >= 0, idx < slots.count, slots[idx] === slot else { return }
        let last = slots.removeLast()
        if idx < slots.count {
            slots[idx] = last
            last.index = idx
        }
        slot.index = -1
        slot.group = nil
    }

    /// Queues an item slot addition to run after all branch sources in this pass have updated.
    func deferAdd(_ slot: RemovalSlot) {
        deferredAdds.append(slot)
        scheduleFlush()
    }

    /// Queues an item slot removal to run after all deferred item additions in this pass.
    func deferRemove(_ slot: RemovalSlot) {
        deferredRemoves.append(slot)
        scheduleFlush()
    }

    func flush() {
        hasPendingFlush = false
        if !isMounted {
            isMounted = true
            let entries = initialEntries
            initialEntries.removeAll()
            for entry in entries {
                if case .varying(let box) = entry { box.appendSources(to: self) }
            }
            for entry in entries {
                switch entry {
                case .single(let slot): add(slot)
                case .varying(let box): box.appendItems(to: self)
                }
            }
        }
        if !deferredAdds.isEmpty {
            let adds = deferredAdds
            deferredAdds.removeAll()
            for slot in adds { add(slot) }
        }
        if !deferredRemoves.isEmpty {
            let removes = deferredRemoves
            deferredRemoves.removeAll()
            for slot in removes { remove(slot) }
        }
    }

    private func scheduleFlush() {
        guard !hasPendingFlush else { return }
        hasPendingFlush = true
        host?.notePendingRemovalGroup(self)
    }
}

/// A part of the tree that comes and goes on its own, such as the content of a branch or an element of a `ForEach`. It
/// tells in which order the views inside hear of what happens to them.
final class LifecycleScope {
    let parent: LifecycleScope?
    let order: LifecycleOrder
    /// The branch or the row it was written in, when it is an element of a container: with it goes the element.
    let around: LifecycleScope?
    /// Whether what is inside goes away before anything else happens, as the content of an `AnyView` and a view with the
    /// identity transition do.
    var goesFirst: Bool
    /// Whether it was taken out of the tree.
    var hasLeft = false
    /// Position of this scope in its container's swap-with-last removal-order list, when it is an element of one.
    let removalSlot: RemovalSlot?
    /// Whether it is an element of a container whose elements hear that they appear in the order they are written.
    let isInOrder: Bool

    init(
        parent: LifecycleScope?,
        order: LifecycleOrder,
        around: LifecycleScope? = nil,
        goesFirst: Bool = false,
        removalSlot: RemovalSlot? = nil,
        isInOrder: Bool = false
    ) {
        self.parent = parent
        self.order = order
        self.around = around
        self.goesFirst = goesFirst
        self.removalSlot = removalSlot
        self.isInOrder = isInOrder
    }

    /// What was taken out of the tree with this inside, if anything was.
    var departed: LifecycleScope? { hasLeft ? self : around?.departed }

    /// This scope and those it is part of, from the outermost.
    var path: [LifecycleScope] {
        var path: [LifecycleScope] = []
        var scope: LifecycleScope? = self
        while let next = scope {
            path.append(next)
            scope = next.parent
        }
        return path.reversed()
    }
}

/// The container that a view is an element of.
///
/// SwiftUI goes over what is written in a container first, which is when it takes note of each `onChange`, and makes its
/// elements afterwards. All of them are parts of the container, however deep in branches they are written.
struct LifecycleContainer {
    let order: Int
    /// Identifies the layout container for flattening/wrapping, which may differ from `order` when an inner container
    /// (like `GridRow` inside `Grid`) shares its parent's lifecycle container [O: AtomicUI/Probes, `nesting`].
    let layout: Int
    /// Where the container is.
    let scope: LifecycleScope?
    /// The branch or the row that is being gone over.
    var written: LifecycleScope?
    /// The branch or the `ForEach` that is making its first elements.
    var slot: LifecycleSlot?
    /// The view around several elements that hears of its life with the first and the last of them.
    var group: LifecycleMarker.Identity?
    /// Whether its elements hear that they appear in the order they are written, as the rows of the Mac's tables do.
    var elementsInOrder = false
    /// Tracks swap-with-last child order for `onDisappear` when this container has dynamic elements.
    var removalGroup: RemovalGroup?
}

/// When a view hears of its life among the others, as in SwiftUI: what is around a part of the tree that comes and goes
/// before what is inside, and in the same part what was made last first.
struct LifecyclePlace {
    let path: [LifecycleScope]
    let order: LifecycleOrder

    init(scope: LifecycleScope?, order: LifecycleOrder) {
        path = scope?.path ?? []
        self.order = order
    }

    func isBefore(_ other: LifecyclePlace) -> Bool {
        for (one, two) in zip(path, other.path) where one !== two {
            return one.isInOrder && two.isInOrder ? one.order < two.order : one.order > two.order
        }
        return path.count == other.path.count ? order > other.order : path.count < other.path.count
    }

    /// Order for `onDisappear`: uses the container's swap-with-last child order when two sibling scopes share a
    /// `RemovalGroup`, matching SwiftUI's `AGSubgraphApply` LIFO traversal [O: AtomicUI/Probes, `closing`].
    func isBeforeForDisappear(_ other: LifecyclePlace) -> Bool {
        for (one, two) in zip(path, other.path) where one !== two {
            if let s1 = one.removalSlot, let s2 = two.removalSlot,
               let g1 = s1.group, g1 === s2.group, s1.index >= 0, s2.index >= 0
            {
                return s1.index > s2.index
            }
            return one.order > two.order
        }
        return path.count == other.path.count ? order > other.order : path.count < other.path.count
    }

    /// The outermost part of those it is in that is gone.
    var element: LifecycleScope? { path.first { $0.departed != nil } }

    var goesFirst: Bool { element?.departed?.goesFirst ?? false }
}

/// The type of a view that may stand for a different number of views as it changes.
protocol _VaryingView {
    /// - Parameter alone: Whether it is where only one view goes, and not in a container.
    static func _varies(alone: Bool) -> Bool
}

extension ForEach: _VaryingView where Content: View {
    static func _varies(alone: Bool) -> Bool { true }
}

extension Optional: _VaryingView where Wrapped: View {
    static func _varies(alone: Bool) -> Bool { true }
}

extension _ConditionalContent: _VaryingView where TrueContent: View, FalseContent: View {
    static func _varies(alone: Bool) -> Bool { true }
}

extension AnyView: _VaryingView {
    static func _varies(alone: Bool) -> Bool { !alone }
}

extension EmptyView: _VaryingView {
    static func _varies(alone: Bool) -> Bool { true }
}

extension Group: _VaryingView where Content: View {
    static func _varies(alone: Bool) -> Bool { _viewVaries(Content.self, alone: alone) }
}

extension ModifiedContent: _VaryingView where Content: View, Modifier: ViewModifier {
    static func _varies(alone: Bool) -> Bool { _viewVaries(Content.self, alone: alone) }
}

extension TupleView: _VaryingView {
    static func _varies(alone: Bool) -> Bool { false }
}

private struct VaryingKey: Hashable {
    let type: ObjectIdentifier
    let alone: Bool
}

private let knownVarying = TypeKnowledge<VaryingKey>()

/// Whether views of `type` may stand for a different number of views as they change, themselves or through the body of a
/// view of the app.
/// - Parameter alone: Whether it is where only one view goes, and not in a container: an `AnyView` is that one.
func _viewVaries(_ type: any View.Type, alone: Bool = false) -> Bool {
    let key = VaryingKey(type: ObjectIdentifier(type), alone: alone)
    if let known = knownVarying[key] { return known }
    // A view whose body holds itself does not go round for ever.
    knownVarying[key] = false
    func body<V: View>(of type: V.Type) -> Bool {
        V.Body.self != Never.self && !isWhole(type) && _viewVaries(V.Body.self, alone: alone)
    }
    let varies = if let varying = type as? any _VaryingView.Type { varying._varies(alone: alone) } else { body(of: type) }
    knownVarying[key] = varies
    return varies
}

/// Whether views of `type` are several views written one after another, and not all of them may be missing.
func _viewIsSeveral(_ type: any View.Type) -> Bool {
    guard let several = type as? any _SeveralViews.Type else { return false }
    let key = ObjectIdentifier(type)
    if let known = knownSeveral[key] { return known }
    let isSeveral = several._isAny
    knownSeveral[key] = isSeveral
    return isSeveral
}

private let knownSeveral = TypeKnowledge<ObjectIdentifier>()

private protocol _SeveralViews {
    /// Whether at least one of them is always there.
    static var _isAny: Bool { get }
}

extension TupleView: _SeveralViews {
    fileprivate static var _isAny: Bool {
        storedFields(of: T.self)?.contains { ($0.type as? any View.Type).map { !_viewVaries($0) } ?? false } ?? false
    }
}

/// A view made of another with modifiers, which is for a container what the one inside is.
@_spi(Host) public protocol _ViewAround {}

private let knownWhole = TypeKnowledge<ObjectIdentifier>()

/// Whether views of `type` are one view for the container they are in whatever they are made of, as the controls are.
/// The body of a view of the app, on the other hand, is as if it were written there.
func isWhole<V: View>(_ type: V.Type) -> Bool {
    guard V.Body.self != Never.self else { return false }
    let key = ObjectIdentifier(type)
    if let known = knownWhole[key] { return known }
    let name = _typeName(type, qualified: true)
    let whole = ["AtomicCore.", "AtomicUI.", "AtomicKit."].contains(where: name.hasPrefix) && !_viewSplits(type)
        && !(type is any _ViewAround.Type)
    knownWhole[key] = whole
    return whole
}

/// Its content, a container whose elements hear that they appear in the order they are written, as the rows of the
/// Mac's tables do: the table makes them one after another, where a stack makes the last first.
@_spi(Host) public struct _ElementsInOrder<Content: View>: _RemoveGlobalActorIsolation, View {
    public typealias Body = Never
    public var content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: Never {
        fatalError("_ElementsInOrder.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(view: _GraphValue<_ElementsInOrder<Content>>, inputs: _ViewInputs) -> _ViewOutputs {
        Content._makeView(view: view[\.content], inputs: inputs.withElementsInOrder())
    }

    nonisolated public static func _makeViewList(view: _GraphValue<_ElementsInOrder<Content>>, inputs: _ViewListInputs) -> _ViewListOutputs {
        Content._makeViewList(view: view[\.content], inputs: inputs)
    }
}
