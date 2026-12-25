import AtomicGraph

private struct MarksScrollTargetsKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Whether there is a `ScrollViewReader` around, which needs to know where views are.
    public var _marksScrollTargets: Bool {
        get { self[MarksScrollTargetsKey.self] }
        set { self[MarksScrollTargetsKey.self] = newValue }
    }
}

/// The node `child`, marked as the place to scroll to for `id`.
func markScrollTarget(_ child: LayoutEngineBox, id: AnyHashable, identity: UInt64) -> LayoutEngineBox {
    let mark = hitItem(HitRegion(id: identity, kind: .scrollTarget, tag: id), frame: LayoutRect(size: .zero),
                       identity: displayIdentity(identity))
    let node = child.redrawing { frame in
        [mark.placed(in: frame)] + child.items(in: frame)
    }
    node.gridRows = child.gridRows
    return node
}

/// A single scroll-target item can resolve any of a collection's unmounted rows.
func scrollTargetFrame(for id: AnyHashable, in item: DisplayListItem) -> LayoutRect? {
    guard case let .hitRegion(region)? = item.content, region.kind == .scrollTarget else { return nil }
    if region.tag == id { return LayoutRect(origin: item.frame, size: item.size) }
    return region.virtualScrollTarget?(id)
}

private extension DisplayListContent? {
    var isMovingScroll: Bool {
        if case .hitRegion(let region)? = self { region.isMoving() } else { false }
    }
}

public struct _VirtualScrollTargetModifier: _RemoveGlobalActorIsolation, ViewModifier {
    let resolve: (AnyHashable) -> LayoutRect?

    public func body(content: Content) -> some View { content }

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let environment = inputs.base.environment
        wrapNode(&outputs, in: inputs) { child in
            guard environment.value._marksScrollTargets else { return child }
            let resolve = modifier.value.value.resolve
            let id = UInt64(modifier.value.id.rawValue)
            return child.redrawing { frame in
                let region = HitRegion(id: id, kind: .scrollTarget, virtualScrollTarget: { tag in
                    guard let target = resolve(tag) else { return nil }
                    return LayoutRect(x: frame.origin.x + target.origin.x, y: frame.origin.y + target.origin.y,
                                      width: target.width, height: target.height)
                })
                return [hitItem(region, frame: frame, identity: displayIdentity(id))] + child.items(in: frame)
            }
        }
        return outputs
    }
}

nonisolated extension View {
    @_spi(Host) nonisolated public func _virtualScrollTargets(
        _ resolve: @escaping (AnyHashable) -> LayoutRect?
    ) -> ModifiedContent<Self, _VirtualScrollTargetModifier> {
        modifier(_VirtualScrollTargetModifier(resolve: resolve))
    }
}

/// What a `ScrollViewReader` holds, as last drawn, so that its scroll views can be moved to a part of it.
public final class _ScrollTargets {
    private var items: [DisplayListItem] = []
    private var pending: (id: AnyHashable, anchor: UnitPoint?, retries: Int)?
    private var correctionScheduled = false
    private var wanted: (id: AnyHashable, anchor: UnitPoint?)?
    private weak var host: GraphHost?

    public init() {}

    /// Scrolls to the view marked `id` once what has changed along with the request is drawn. The last request wins.
    public func request(_ id: AnyHashable, anchor: UnitPoint?) {
        guard let host else { return }
        let isWaiting = wanted != nil
        wanted = (id, anchor)
        guard !isWaiting else { return }
        host.enqueueAfterDrawing { [weak self] in
            guard let self, let wanted = self.wanted else { return }
            self.wanted = nil
            self.scroll(to: wanted.id, anchor: wanted.anchor)
        }
    }

    /// Moves the scroll views around the view marked `id`, the inner one first. With no anchor they move as little
    /// as it takes to show it. An estimated target is corrected after the scroll view has mounted the real row.
    func scroll(to id: AnyHashable, anchor: UnitPoint?) {
        pending = nil
        guard let target = target(for: id) else { return }
        if reveal(target.frame, in: target.scrollers, anchor: anchor), target.estimated {
            pending = (id, anchor, 8)
        }
    }

    func update(_ items: [DisplayListItem], host: GraphHost?) {
        self.items = items
        self.host = host
        guard pending != nil, !correctionScheduled, let host else { return }
        correctionScheduled = true
        host.enqueueViewportUpdate { [weak self] _ in
            guard let self else { return }
            self.correctionScheduled = false
            guard let request = self.pending else { return }
            self.pending = nil
            guard let target = self.target(for: request.id) else { return }
            // Corrected once it gets there: it is drawn on every step.
            if target.scrollers.contains(where: { $0.content.isMovingScroll }) {
                self.pending = request
                return
            }
            let moved = self.reveal(target.frame, in: target.scrollers, anchor: request.anchor)
            if (moved || target.estimated) && request.retries > 1 {
                self.pending = (request.id, request.anchor, request.retries - 1)
            }
        }
    }

    private typealias Target = (frame: LayoutRect, scrollers: [DisplayListItem], estimated: Bool)

    /// The views that are there come first: looking for `id` among the rows of a lazy stack that are not may take long.
    private func target(for id: AnyHashable) -> Target? {
        target(for: id, estimated: false) ?? target(for: id, estimated: true)
    }

    private func target(for id: AnyHashable, estimated: Bool) -> Target? {
        // The scroll views that are open at each point of the list, `nil` standing for other clips and effects.
        var open: [DisplayListItem?] = []
        var scroller: DisplayListItem?
        for item in items {
            switch item.content {
            case .hitRegion(let region)? where region.kind == .scroll:
                scroller = item
            case .hitRegion(let region)? where region.kind == .scrollTarget:
                if (region.tag == nil) == estimated, let target = scrollTargetFrame(for: id, in: item) {
                    return (target, open.compactMap { $0 }, estimated)
                }
            case .beginClip?, .beginOpacity?:
                // A scroll view draws its region and then the clip of the same frame.
                let own = scroller.flatMap { $0.frame == item.frame && $0.size == item.size ? $0 : nil }
                open.append(own)
                scroller = nil
            case .beginMask?, .beginBlend?, .beginShadow?, .beginBlur?, .beginColorMatrix?, .beginFilter?, .beginGroup?, .beginScale?, .beginTransform?, .beginAnimation?, .beginTransition?:
                open.append(nil)
            case .endEffect?:
                _ = open.popLast()
            default:
                break
            }
        }
        return nil
    }

    private func reveal(_ target: LayoutRect, in scrollers: [DisplayListItem], anchor: UnitPoint?) -> Bool {
        var moved = false
        var origin = target.origin
        var size = target.size
        for scroller in scrollers.reversed() {
            guard case .hitRegion(let region)? = scroller.content else { continue }
            let covered = region.covered
            let frame = LayoutRect(x: scroller.frame.x + covered.leading, y: scroller.frame.y + covered.top,
                                   width: scroller.size.width - covered.horizontal,
                                   height: scroller.size.height - covered.vertical)
            /// How far the content has to move along one axis.
            func movement(_ start: Double, _ length: Double, _ from: Double, _ room: Double, _ anchor: Double?)
                -> Double {
                if let anchor { return from + anchor * room - (start + anchor * length) }
                if start < from { return from - start }
                return min(0, max(from - start, from + room - (start + length)))
            }
            moved = region.scroll(
                movement(origin.x, size.width, frame.minX, frame.width, anchor.map { Double($0.x) }),
                movement(origin.y, size.height, frame.minY, frame.height, anchor.map { Double($0.y) })) || moved
            // Further out, what has to be seen is the scroll view just moved.
            origin = frame.origin
            size = frame.size
        }
        return moved
    }
}

/// Keeps what is drawn inside, for `_ScrollTargets`.
public struct _ScrollReaderModifier: _RemoveGlobalActorIsolation, ViewModifier {
    public var targets: _ScrollTargets

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_ScrollReaderModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        weak let host = inputs.base.host
        wrapNode(&outputs, in: inputs) { child in
            let targets = value.value.targets
            return child.redrawing { frame in
                let items = child.items(in: frame)
                targets.update(items, host: host)
                return items
            }
        }
        return outputs
    }
}

/// Marks a view as the place to scroll to for an identifier.
public struct _ScrollTargetModifier: _RemoveGlobalActorIsolation, ViewModifier {
    public var id: AnyHashable?

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_ScrollTargetModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        let environment = inputs.base.environment
        wrapNode(&outputs, in: inputs) { child in
            guard environment.value._marksScrollTargets, let id = value.value.id else { return child.redrawing { child.items(in: $0) } }
            return markScrollTarget(child, id: id, identity: UInt64(value.id.rawValue))
        }
        return outputs
    }
}

nonisolated extension View {
    nonisolated public func _scrollReader(_ targets: _ScrollTargets) -> ModifiedContent<Self, _ScrollReaderModifier> {
        modifier(_ScrollReaderModifier(targets: targets))
    }

    nonisolated public func _scrollTarget(_ id: AnyHashable?) -> ModifiedContent<Self, _ScrollTargetModifier> {
        modifier(_ScrollTargetModifier(id: id))
    }

    /// Gives this view an identity: with another one it starts again, and `scrollTo` finds it by it.
    nonisolated public func id<ID: Hashable>(_ id: ID) -> _IdentifiedContent<Self, ID> {
        _IdentifiedContent(content: self, identifier: id)
    }
}

extension _IdentifiedContent: _VaryingView {
    static func _varies(alone: Bool) -> Bool { true }
}

/// A view that is made anew when its identifier changes.
public struct _IdentifiedContent<Content: View, ID: Hashable>: _RemoveGlobalActorIsolation, View {
    public typealias Body = Never

    var content: Content
    var identifier: ID

    public var body: Never {
        fatalError("_IdentifiedContent.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<_IdentifiedContent>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let source = view.value
        // One row, keyed by the identifier, so that a new one replaces it.
        let row = { () -> ForEach<CollectionOfOne<ID>, ID, Content> in
            let value = source.value
            return ForEach(CollectionOfOne(value.identifier), id: \.self) { _ in value.content }
        }
        return ForEach<CollectionOfOne<ID>, ID, Content>.makeSingleRow(source: row, inputs: inputs)
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<_IdentifiedContent>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}
