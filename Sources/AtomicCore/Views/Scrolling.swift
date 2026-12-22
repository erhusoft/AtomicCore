import AtomicGraph
import Foundation
import struct AtomicGraphics.CGPoint
import struct AtomicGraphics.CGSize

private struct ScrollIndicatorThicknessKey: EnvironmentKey {
    static let defaultValue = 4.0
}

extension EnvironmentValues {
    @_spi(Host) public var _scrollIndicatorThickness: Double {
        get { self[ScrollIndicatorThicknessKey.self] }
        set { self[ScrollIndicatorThicknessKey.self] = newValue }
    }
}

private struct ScrollerGutterKey: EnvironmentKey {
    static let defaultValue = 0.0
}

extension EnvironmentValues {
    /// The room a scroll bar takes beside what it scrolls, or 0 where it floats over it.
    @_spi(Host) public var _scrollerGutter: Double {
        get { self[ScrollerGutterKey.self] }
        set { self[ScrollerGutterKey.self] = newValue }
    }
}

/// Shows the part of its content that fits, moved by what has been scrolled. `ScrollView` is built on it and owns the
/// position.
public struct _ScrollModifier: ViewModifier {
    public var axes: Axis.Set
    public var showsIndicators: Bool
    /// How far the content has been scrolled from its beginning.
    public var offset: LayoutPoint
    public var onScroll: (LayoutPoint) -> Void
    /// Whether scrolling is turned off: the content is still clipped, and a scroll goes on to what is around it.
    public var isDisabled = false
    /// The axes whose indicator is drawn, among those that scroll.
    public var indicatorAxes: Axis.Set = [.horizontal, .vertical]
    var settle: _ScrollTargetResolver? = nil
    /// Where `offset` is kept, if it is. Read as the view is laid out, so that scrolling does not make the content again.
    var position: Binding<LayoutPoint>? = nil
    /// Whether a scroll bar may take room beside the content. One that is only hidden still takes it [O].
    var hasBar = true
    /// The room a scroll bar takes beside the content.
    var gutter = 0.0

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_ScrollModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var content = inputs
        content.isInScrollView = true
        let extent = ContainerExtent(in: inputs.owner, host: inputs.base.host)
        content.containerExtent = extent
        var outputs = body(_Graph(), content)
        let value = modifier.value
        let environment = inputs.base.environment
        weak let host = inputs.base.host
        let frameTick = inputs.owner.apply { Attribute(value: 0 as UInt64) }
        let lazyScroll = LazyScroll(host: host, frameTick: frameTick)
        wrapNode(&outputs, owner: inputs.owner) { child in
            _ = frameTick.value
            let values = environment.value
            let settings = values._scrollSettings
            let request = values._scrollPositionRequest
            let observers = values._scrollGeometryObservers
            var scroll = value.value
            if let position = scroll.position { scroll.offset = position.wrappedValue }
            scroll.gutter = values._scrollerGutter
            return scroll.node(around: child.padded(by: settings.contentMargins), identity: UInt64(value.id.rawValue),
                                    request: request, settings: settings, extent: extent,
                                    report: { action in host?.asyncTransaction { _ in action() } },
                                    indicatorThickness: values._scrollIndicatorThickness, lazyScroll: lazyScroll,
                                    keepOffset: { point in
                                        host?.enqueueViewportUpdate { _ in scroll.onScroll(point) }
                                    }) { geometry in
                guard let host else { return }
                let updates = observers.compactMap { observer in
                    observer.update(geometry).map { (action: $0, affectsLayout: observer.affectsLayout) }
                }
                guard !updates.isEmpty else { return }
                let apply: (GraphHost) -> Void = { _ in updates.forEach { $0.action() } }
                if updates.contains(where: \.affectsLayout) { host.enqueueViewportUpdate(apply) }
                else { host.asyncTransaction(Transaction(), apply) }
            }
        }
        return outputs
    }

    private func node(
        around child: LayoutEngineBox, identity: UInt64, request: _ScrollPositionRequest?,
        settings: _ScrollSettings, extent: ContainerExtent, report: @escaping (@escaping () -> Void) -> Void,
        indicatorThickness: Double,
        lazyScroll: LazyScroll, keepOffset: @escaping (LayoutPoint) -> Void,
        updateGeometry: @escaping (ScrollGeometry) -> Void
    ) -> LayoutEngineBox {
        let given = request?.position.wrappedValue.type
        /// Where the content is asked to be; the view the user scrolled to is already there.
        let requested: ScrollPosition.PositionType? = if case .id(let id)? = given, request?.idShown != nil, lazyScroll.shownID == id {
            .user
        } else { given }
        let margins = settings.contentMargins
        let horizontal = axes.contains(.horizontal)
        let vertical = axes.contains(.vertical)
        /// The size of the content in a viewport of `width` by `height`: unbounded along the axes that scroll.
        func content(_ width: Double?, _ height: Double?) -> LayoutSize {
            child.size(ProposedLayoutSize(width: horizontal ? nil : width, height: vertical ? nil : height))
        }
        // A scroll view of one axis with a bar beside its content offers the content less room once it has something to
        // scroll, and is that much larger than it [O]. One of both axes offers no size at all, and is not changed.
        let bar = showsIndicators && hasBar && horizontal != vertical ? gutter : 0
        /// The size of the content in a viewport of `width` by `height`, and the room the bar takes beside it.
        func fitted(_ width: Double?, _ height: Double?) -> (size: LayoutSize, bar: Double) {
            guard bar > 0, let length = vertical ? height : width, length.isFinite else { return (content(width, height), 0) }
            func overflows(_ size: LayoutSize) -> Bool { (vertical ? size.height : size.width) > length }
            let narrow = vertical ? content(width.map { max(0, $0 - bar) }, height) : content(width, height.map { max(0, $0 - bar) })
            // Content that has more to show by far with less room has it with the whole of it too.
            if overflows(narrow), (vertical ? narrow.height : narrow.width) > length * 3 { return (narrow, bar) }
            let whole = content(width, height)
            return overflows(whole) ? (narrow, bar) : (whole, 0)
        }
        let node = LayoutEngineBox(
            priority: child.priority,
            measure: { proposal in
                let (size, bar) = fitted(proposal.width, proposal.height)
                func side(_ scrolls: Bool, _ proposed: Double?, _ ideal: Double) -> Double {
                    guard scrolls, let proposed, proposed.isFinite else { return ideal }
                    return proposed
                }
                return LayoutSize(
                    width: side(horizontal, proposal.width, size.width + (vertical ? bar : 0)),
                    height: side(vertical, proposal.height, size.height + (horizontal ? bar : 0)))
            },
            draw: { frame in
                let (size, bar) = fitted(frame.width, frame.height)
                extent.update(LayoutSize(width: max(0, frame.width - bar - margins.leading - margins.trailing),
                                         height: max(0, frame.height - margins.top - margins.bottom)))
                let maxX = horizontal ? max(0, size.width - frame.width) : 0
                let maxY = vertical ? max(0, size.height - frame.height) : 0
                func clamp(_ point: LayoutPoint) -> LayoutPoint {
                    LayoutPoint(x: point.x.isFinite ? min(max(point.x, 0), maxX) : 0,
                                y: point.y.isFinite ? min(max(point.y, 0), maxY) : 0)
                }
                func contentFrame(at point: LayoutPoint) -> LayoutRect {
                    let spareX = max(0, frame.width - size.width), spareY = max(0, frame.height - size.height)
                    let anchor = settings.alignmentAnchor
                    return LayoutRect(
                        x: horizontal ? frame.origin.x - point.x + spareX * Double(anchor?.x ?? 0)
                            : frame.origin.x + (frame.width - bar - size.width) / 2,
                        y: vertical ? frame.origin.y - point.y + spareY * Double(anchor?.y ?? 0)
                            : frame.origin.y + (frame.height - bar - size.height) / 2,
                        width: size.width, height: size.height)
                }
                var position = offset
                switch requested {
                case .point(let x, let y): position = LayoutPoint(x: x ?? position.x, y: y ?? position.y)
                case .edge(.top): position.y = 0
                case .edge(.bottom): position.y = maxY
                case .edge(.leading): position.x = 0
                case .edge(.trailing): position.x = maxX
                default: break
                }
                let limits = LayoutPoint(x: maxX, y: maxY)
                if requested == nil || requested == .user, LazyDrawing.current.record != nil,
                   let anchored = lazyScroll.anchored(position, limit: limits, initial: settings.initialAnchor,
                                                      sizeChanges: settings.sizeChangesAnchor) {
                    position = anchored
                    keepOffset(anchored)
                }
                position = clamp(position)
                var drawing = LazyDrawing.current
                drawing.scrollsVertically = vertical || !horizontal
                drawing.visible = frame
                // Settling on a view needs the ones further than what is shown.
                drawing.margin = settle == nil ? LazyDrawing.nearby
                    : max(LazyDrawing.nearby, horizontal ? frame.width : 0, vertical ? frame.height : 0)
                // Only what is drawn to be shown asks for rows, not what is drawn to look for something in it.
                let shown = drawing.record == nil ? nil : lazyScroll
                drawing.scroll = shown
                func draw(at place: LayoutRect) -> [DisplayListItem] {
                    shown?.begin(at: place.origin, visible: frame)
                    return drawing.draw { child.items(in: place) }
                }
                let limit = LayoutPoint(x: maxX, y: maxY)
                if case .id? = requested {} else { position = shown?.position(movingTo: position) ?? position }
                var place = contentFrame(at: position)
                var contentItems = draw(at: place)
                if requested == nil, let displacement = shown?.displacement(limit: limit) {
                    shown?.displace(displacement)
                    position = LayoutPoint(x: position.x + displacement.x, y: position.y + displacement.y)
                    keepOffset(LayoutPoint(x: offset.x + displacement.x, y: offset.y + displacement.y))
                    place = contentFrame(at: position)
                    contentItems = draw(at: place)
                }
                if case .id(let id) = requested,
                   let target = contentItems.lazy.compactMap({ scrollTargetFrame(for: id, in: $0) }).first {
                    let anchor = request?.position.wrappedValue.anchor ?? request?.anchor ?? .topLeading
                    let next = clamp(LayoutPoint(
                        x: target.origin.x - place.origin.x + anchor.x * (target.width - frame.width),
                        y: target.origin.y - place.origin.y + anchor.y * (target.height - frame.height)))
                    let step = shown?.position(movingTo: next) ?? next
                    if position != step {
                        position = step
                        place = contentFrame(at: position)
                        contentItems = draw(at: place)
                    }
                }
                shown?.end(at: position, limit: limit)
                let x = position.x, y = position.y
                let current = position
                let geometry = ScrollGeometry(
                    graphicsContentOffset: .init(x: x, y: y),
                    graphicsContentSize: .init(width: size.width, height: size.height),
                    graphicsContainerSize: .init(width: frame.width, height: frame.height))
                var shownGeometry = geometry
                if margins != EdgeInsets() {
                    shownGeometry.contentInsets = margins
                    shownGeometry.graphicsContentOffset = .init(x: x - margins.leading, y: y - margins.top)
                    shownGeometry.graphicsContentSize = .init(width: size.width - margins.leading - margins.trailing,
                                                              height: size.height - margins.top - margins.bottom)
                }
                updateGeometry(shownGeometry)
                if shown != nil {
                    reportTargets(contentItems, in: frame, request: requested == .user ? request : nil,
                                  settings: settings, lazyScroll: lazyScroll, report: report)
                }
                func enter(_ phase: ScrollPhase) {
                    let old = lazyScroll.phase
                    guard phase != old, !settings.phaseObservers.isEmpty else { return }
                    lazyScroll.phase = phase
                    report { settings.phaseObservers.forEach { $0(old, phase, shownGeometry) } }
                }
                let targets = settle == nil ? [] : contentItems.compactMap { item -> LayoutRect? in
                    guard case let .hitRegion(region)? = item.content, region.kind == .scrollTarget, region.virtualScrollTarget == nil else { return nil }
                    return LayoutRect(x: item.frame.x - place.origin.x, y: item.frame.y - place.origin.y,
                                      width: item.size.width, height: item.size.height)
                }
                func scroll(_ deltaX: Double, _ deltaY: Double, phase: _ScrollWheelPhase, fromWheel: Bool) -> Bool {
                    guard !isDisabled else { return false }
                    if fromWheel { enter(phase == .active ? .interacting : phase == .discrete ? .animating : .idle) }
                    defer { if fromWheel, phase == .discrete { enter(.idle) } }
                    let proposed = clamp(LayoutPoint(x: x - deltaX, y: y - deltaY))
                    let next: LayoutPoint
                    if fromWheel, phase != .active, let settle {
                        next = clamp(settle(proposed, LayoutPoint(x: -deltaX, y: -deltaY), geometry, targets))
                    } else {
                        next = proposed
                    }
                    guard next != current else { return false }
                    onScroll(next)
                    if let binding = request?.position, !binding.wrappedValue.isPositionedByUser {
                        binding.wrappedValue = .positionedByUser
                    }
                    return true
                }
                let region = HitRegion(id: identity, kind: .scroll,
                    scroll: { scroll($0, $1, phase: .discrete, fromWheel: false) },
                    wheel: { scroll($0, $1, phase: $2, fromWheel: true) })
                region.isMoving = { [weak lazyScroll] in lazyScroll?.isMoving == true }
                let small = displayIdentity(identity)
                func item(_ rect: LayoutRect, _ content: DisplayListContent) -> DisplayListItem {
                    DisplayListItem(
                        frame: rect.origin, size: rect.size, version: DisplayVersion(value: 1), identity: small,
                        payload: 5, content: content)
                }
                var items = [hitItem(region, frame: frame, identity: small),
                             item(frame, settings.isClipDisabled ? .beginOpacity(1)
                                 : .beginClip(cornerRadius: 0, isEllipse: false))]
                items += contentItems
                items.append(item(frame, .endEffect))
                let whole = frame
                let around = settings.indicatorMargins
                let frame = around == EdgeInsets() ? whole : LayoutRect(
                    x: whole.minX + around.leading, y: whole.minY + around.top,
                    width: max(0, whole.width - around.leading - around.trailing),
                    height: max(0, whole.height - around.top - around.bottom))
                if showsIndicators, indicatorAxes.contains(.vertical), maxY > 0 {
                    let length = min(frame.height, max(20, frame.height * whole.height / size.height))
                    let thickness = min(indicatorThickness, max(0, frame.width - 2))
                    let travel = max(1, frame.height - length)
                    let top = frame.origin.y + (frame.height - length) * y / maxY
                    let trackWidth = min(10, frame.width)
                    let trackRect = LayoutRect(x: frame.origin.x + frame.width - trackWidth, y: frame.origin.y,
                                               width: trackWidth, height: frame.height)
                    if !isDisabled {
                        let thumbId = identity &* 1_140_071_481_932_319_8485 &+ 1
                        let dragRegion = HitRegion(id: thumbId, kind: .drag, drag: { point, _ in
                            let fraction = min(max((point.y - length / 2) / travel, 0), 1)
                            let next = clamp(LayoutPoint(x: x, y: fraction * maxY))
                            guard next != current else { return }
                            onScroll(next)
                            if let binding = request?.position, !binding.wrappedValue.isPositionedByUser {
                                binding.wrappedValue = .positionedByUser
                            }
                        })
                        items.append(hitItem(dragRegion, frame: trackRect, identity: displayIdentity(thumbId)))
                    }
                    items.append(item(
                        LayoutRect(x: frame.origin.x + frame.width - thickness - 2, y: top, width: thickness, height: length),
                        .capsule(colorRed: 0.5, colorGreen: 0.5, colorBlue: 0.5, colorAlpha: 0.5)))
                }
                if showsIndicators, indicatorAxes.contains(.horizontal), maxX > 0 {
                    let length = min(frame.width, max(20, frame.width * whole.width / size.width))
                    let thickness = min(indicatorThickness, max(0, frame.height - 2))
                    let travel = max(1, frame.width - length)
                    let left = frame.origin.x + (frame.width - length) * x / maxX
                    let trackHeight = min(10, frame.height)
                    let trackRect = LayoutRect(x: frame.origin.x, y: frame.origin.y + frame.height - trackHeight,
                                               width: frame.width, height: trackHeight)
                    if !isDisabled {
                        let thumbId = identity &* 1_140_071_481_932_319_8485 &+ 2
                        let dragRegion = HitRegion(id: thumbId, kind: .drag, drag: { point, _ in
                            let fraction = min(max((point.x - length / 2) / travel, 0), 1)
                            let next = clamp(LayoutPoint(x: fraction * maxX, y: y))
                            guard next != current else { return }
                            onScroll(next)
                            if let binding = request?.position, !binding.wrappedValue.isPositionedByUser {
                                binding.wrappedValue = .positionedByUser
                            }
                        })
                        items.append(hitItem(dragRegion, frame: trackRect, identity: displayIdentity(thumbId)))
                    }
                    items.append(item(
                        LayoutRect(x: left, y: frame.origin.y + frame.height - thickness - 2, width: length, height: thickness),
                        .capsule(colorRed: 0.5, colorGreen: 0.5, colorBlue: 0.5, colorAlpha: 0.5)))
                }
                return items
            })
        node.blocksStandardGuides = true
        return node
    }
}

extension LayoutEngineBox {
    /// This node with `margins` around it.
    func padded(by margins: EdgeInsets) -> LayoutEngineBox {
        guard margins != EdgeInsets() else { return self }
        let across = margins.leading + margins.trailing, down = margins.top + margins.bottom
        return LayoutEngineBox(priority: priority, measure: { proposal in
            let size = self.size(ProposedLayoutSize(width: proposal.width.map { max(0, $0 - across) },
                                                    height: proposal.height.map { max(0, $0 - down) }))
            return LayoutSize(width: size.width + across, height: size.height + down)
        }, draw: { frame in
            self.items(in: LayoutRect(x: frame.minX + margins.leading, y: frame.minY + margins.top,
                                      width: max(0, frame.width - across), height: max(0, frame.height - down)))
        })
    }
}

/// Says which of the marked views in `items` are shown in `frame`, to those that asked.
private func reportTargets(
    _ items: [DisplayListItem], in frame: LayoutRect, request: _ScrollPositionRequest?, settings: _ScrollSettings,
    lazyScroll: LazyScroll, report: (@escaping () -> Void) -> Void
) {
    guard request?.idShown != nil || !settings.visibilityObservers.isEmpty else { return }
    let targets = items.compactMap { item -> (id: AnyHashable, frame: LayoutRect)? in
        guard case let .hitRegion(region)? = item.content, region.kind == .scrollTarget, let id = region.tag else { return nil }
        return (id, LayoutRect(origin: item.frame, size: item.size))
    }
    if let request, let idShown = request.idShown {
        let anchor = request.anchor ?? .topLeading
        let point = LayoutPoint(x: frame.minX + frame.width * anchor.x, y: frame.minY + frame.height * anchor.y)
        // The view the anchor is over, or the nearest one.
        func distance(_ rect: LayoutRect) -> Double {
            max(rect.minX - point.x, point.x - rect.maxX, 0) + max(rect.minY - point.y, point.y - rect.maxY + 0.5, 0)
        }
        if let id = targets.min(by: { distance($0.frame) < distance($1.frame) })?.id, lazyScroll.shownID != id {
            let isFirst = lazyScroll.shownID == nil
            lazyScroll.shownID = id
            if !isFirst || lazyScroll.hasBeenScrolled { report { idShown(id) } }
        }
    }
    for observer in settings.visibilityObservers {
        let shown = targets.filter {
            let fraction = visibleFraction(of: $0.frame, in: frame)
            return fraction > 0 && fraction >= observer.threshold
        }.map(\.id)
        if observer.last != shown {
            observer.last = shown
            report { observer.update(shown) }
        }
    }
}

/// Keeps a page in the hierarchy, with its state, while only the active one takes room and is drawn. Navigation is
/// built on it.
public struct _PageModifier: ViewModifier {
    public var isActive: Bool

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_PageModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, owner: inputs.owner) { child in
            let isActive = value.value.isActive
            return LayoutEngineBox(
                priority: child.priority,
                measure: { isActive ? child.size($0) : .zero },
                draw: { isActive ? child.items(in: $0) : [] })
        }
        return outputs
    }
}

@_spi(Host) public typealias _ScrollTargetResolver = (
    _ proposed: LayoutPoint, _ movement: LayoutPoint, _ geometry: ScrollGeometry, _ targets: [LayoutRect]
) -> LayoutPoint

extension View {
    nonisolated public func _scrollable(
        _ axes: Axis.Set, showsIndicators: Bool, offset: LayoutPoint, isDisabled: Bool = false,
        indicatorAxes: Axis.Set = [.horizontal, .vertical], onScroll: @escaping (LayoutPoint) -> Void
    ) -> ModifiedContent<Self, _ScrollModifier> {
        modifier(_ScrollModifier(axes: axes, showsIndicators: showsIndicators, offset: offset, onScroll: onScroll,
                                 isDisabled: isDisabled, indicatorAxes: indicatorAxes))
    }

    @_spi(Host) nonisolated public func _scrollable(
        _ axes: Axis.Set, showsIndicators: Bool, position: Binding<LayoutPoint>, isDisabled: Bool,
        indicatorAxes: Axis.Set, hasBar: Bool = true, settle: _ScrollTargetResolver?
    ) -> ModifiedContent<Self, _ScrollModifier> {
        modifier(_ScrollModifier(axes: axes, showsIndicators: showsIndicators, offset: .zero,
                                 onScroll: { position.wrappedValue = $0 }, isDisabled: isDisabled,
                                 indicatorAxes: indicatorAxes, settle: settle, position: position, hasBar: hasBar))
    }

    nonisolated public func _page(isActive: Bool) -> ModifiedContent<Self, _PageModifier> {
        modifier(_PageModifier(isActive: isActive))
    }
}

/// Hands the wheel and trackpad scrolling over its view to `handler`, which says whether it used it; what it does not
/// use goes on to the views around it, such as the scroll view that holds this one.
public struct _ScrollWheelModifier: ViewModifier {
    public var handler: (_ deltaX: Double, _ deltaY: Double) -> Bool

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_ScrollWheelModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, owner: inputs.owner) { child in
            let handler = value.value.handler
            let identity = UInt64(value.id.rawValue)
            return LayoutEngineBox(
                priority: child.priority,
                measure: { child.size($0) },
                draw: { frame in
                    let region = HitRegion(id: identity, kind: .scroll, scroll: { handler($0, $1) })
                    return [hitItem(region, frame: frame, identity: displayIdentity(identity))] + child.items(in: frame)
                })
        }
        return outputs
    }
}

extension View {
    /// Hands the scrolling over this view to `handler`, which returns whether it used it.
    nonisolated public func _onScrollWheel(
        _ handler: @escaping (_ deltaX: Double, _ deltaY: Double) -> Bool
    ) -> ModifiedContent<Self, _ScrollWheelModifier> {
        modifier(_ScrollWheelModifier(handler: handler))
    }
}
