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
public struct _ScrollModifier: _RemoveGlobalActorIsolation, ViewModifier {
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
    var isDark = false
    /// The axes along which the content goes past its ends, when the trackpad pulls it.
    var bounceAxes: Axis.Set = []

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
        content.container = nil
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
            scroll.isDark = values.colorScheme == .dark
            return scroll.node(around: child.padded(by: settings.contentMargins), identity: UInt64(value.id.rawValue),
                                    request: request, settings: settings, extent: extent,
                                    report: { action in host?.asyncTransaction { _ in action() } },
                                    indicatorThickness: values._scrollIndicatorThickness, displayScale: values.displayScale,
                                    lazyScroll: lazyScroll,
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
        displayScale: Double,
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
        func content(_ width: CGFloat?, _ height: CGFloat?) -> LayoutSize {
            child.size(ProposedLayoutSize(width: horizontal ? nil : width, height: vertical ? nil : height))
        }
        /// How far the bars are from the edges: as far as asked for them, or as the content when nothing was.
        func barMargins(within safe: LayoutInsets) -> EdgeInsets {
            settings.indicatorMargins == EdgeInsets() && safe == .zero ? margins : settings.indicatorMargins
        }
        /// A scroll view of one axis with a bar beside its content offers the content less room once it has something to
        /// scroll, and is that much larger than it [O]. One of both axes offers no size at all, and is not changed.
        func barRoom(within safe: LayoutInsets) -> Double {
            guard showsIndicators, hasBar, !settings.barIsInMargins, horizontal != vertical, gutter > 0 else { return 0 }
            let edges = barMargins(within: safe)
            return gutter + (vertical ? edges.trailing : edges.bottom)
        }
        /// The size of the content in a viewport of `width` by `height`, and the room the bar takes beside it.
        func fitted(_ width: CGFloat?, _ height: CGFloat?, within safe: LayoutInsets = .zero) -> (size: LayoutSize, bar: Double) {
            // The one at the side is never wider than what is offered [O: AtomicUI/Probes, `random-layout`].
            let bar = min(barRoom(within: safe), vertical ? width ?? .infinity : .infinity)
            guard bar > 0, let length = vertical ? height : width, length.isFinite else { return (content(width, height), 0) }
            func overflows(_ size: LayoutSize) -> Bool { (vertical ? size.height : size.width) > length }
            let narrow = vertical ? content(width.map { max(0, $0 - bar) }, height) : content(width, height.map { max(0, $0 - bar) })
            // Content that has more to show by far with less room has it with the whole of it too.
            if overflows(narrow), (vertical ? narrow.height : narrow.width) > length * 3 { return (narrow, bar) }
            var whole = content(width, height)
            // What it shows across is as large as it is, and it is as long as that makes it: what changes with the room
            // across may not need to scroll then [O: AtomicUI/Probes, `random-layout`].
            if vertical, let width, whole.width < width, overflows(whole) { whole = content(whole.width, height) }
            if horizontal, let height, whole.height < height, overflows(whole) { whole = content(width, whole.height) }
            return overflows(whole) ? (narrow, bar) : (whole, 0)
        }
        /// The room the bars of both axes take in a scroll view of size `room` that shows content of size `size`.
        func barRooms(for size: LayoutSize, in room: LayoutSize) -> LayoutSize {
            guard showsIndicators, hasBar, gutter > 0 else { return .zero }
            var isTall = size.height > room.height
            let isWide = size.width > room.width - (isTall ? gutter : 0)
            if isWide { isTall = size.height > room.height - gutter }
            return LayoutSize(width: isTall ? gutter : 0, height: isWide ? gutter : 0)
        }
        let node = LayoutEngineBox(
            priority: child.priority,
            measure: { proposal in
                let (size, bar) = fitted(proposal.width, proposal.height)
                func side(_ scrolls: Bool, _ proposed: CGFloat?, _ ideal: CGFloat) -> CGFloat {
                    guard scrolls, let proposed else { return ideal }
                    return proposed
                }
                return LayoutSize(
                    width: side(horizontal, proposal.width, size.width + (vertical ? bar : 0)),
                    height: side(vertical, proposal.height, size.height + (horizontal ? bar : 0)))
            },
            draw: { whole in
                // What scrolls shows behind the safe area at the edges of the scroll view, though it stops before it.
                let region = settings.staysInSafeArea ? nil : SafeArea.region
                let safe = region?.insets(of: whole) ?? .zero
                let along = LayoutInsets(top: vertical ? safe.top : 0, leading: horizontal ? safe.leading : 0,
                                         bottom: vertical ? safe.bottom : 0, trailing: horizontal ? safe.trailing : 0)
                let reached = region?.reaching(from: whole, edges: .all) ?? whole
                let (size, bar) = fitted(whole.width, whole.height, within: along)
                // The bars of both axes take their room from what shows, not from the content.
                let taken = horizontal && vertical ? barRooms(for: size, in: whole.size) : .zero
                func shrunk(_ rect: LayoutRect) -> LayoutRect {
                    LayoutRect(x: rect.minX, y: rect.minY, width: max(0, rect.width - taken.width), height: max(0, rect.height - taken.height))
                }
                let frame = shrunk(whole), visible = shrunk(reached)
                extent.update(LayoutSize(width: max(0, frame.width - bar - margins.leading - margins.trailing),
                                         height: max(0, frame.height - margins.top - margins.bottom)))
                let maxX = horizontal ? max(0, size.width - frame.width) : 0
                let maxY = vertical ? max(0, size.height - frame.height) : 0
                func clamp(_ point: LayoutPoint) -> LayoutPoint {
                    LayoutPoint(x: point.x.isFinite ? min(max(point.x, 0), maxX) : 0,
                                y: point.y.isFinite ? min(max(point.y, 0), maxY) : 0)
                }
                /// What scrolls begins at a whole pixel.
                func pixel(_ place: Double) -> Double {
                    displayScale > 0 ? (place * displayScale + 0.5).rounded(.down) / displayScale : place
                }
                let stretch = lazyScroll.stretch(displayScale: displayScale)
                func contentFrame(at position: LayoutPoint) -> LayoutRect {
                    let point = LayoutPoint(x: position.x + stretch.x, y: position.y + stretch.y)
                    let spareX = max(0, frame.width - size.width), spareY = max(0, frame.height - size.height)
                    // Smaller content is in the middle of what scrolls both ways, and at the beginning of what scrolls one.
                    let anchor = settings.alignmentAnchor ?? (horizontal && vertical ? .center : nil)
                    return LayoutRect(
                        x: horizontal ? pixel(frame.origin.x + spareX * Double(anchor?.x ?? 0)) - point.x
                            : pixel(frame.origin.x + (frame.width - bar - size.width) / 2),
                        y: vertical ? pixel(frame.origin.y + spareY * Double(anchor?.y ?? 0)) - point.y
                            : pixel(frame.origin.y + (frame.height - bar - size.height) / 2),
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
                let unclamped = position
                position = clamp(position)
                var drawing = LazyDrawing.followed
                drawing.scrollsVertically = vertical || !horizontal
                drawing.visible = visible
                drawing.pinningArea = frame
                // Settling on a view needs the ones further than what is shown.
                drawing.margin = settle == nil ? LazyDrawing.nearby
                    : max(LazyDrawing.nearby, horizontal ? frame.width : 0, vertical ? frame.height : 0)
                // Only what is drawn to be shown asks for rows, not what is drawn to look for something in it.
                let shown = drawing.record == nil ? nil : lazyScroll
                drawing.scroll = shown
                func draw(at place: LayoutRect) -> [DisplayListItem] {
                    LayoutEngineBox.markDependsOnOrigin()
                    shown?.begin(at: place.origin, visible: visible)
                    var spaces = DrawingCoordinateSpaces.current
                    let container = LayoutRect(x: frame.minX + margins.leading, y: frame.minY + margins.top,
                                               width: max(0, frame.width - margins.leading - margins.trailing),
                                               height: max(0, frame.height - margins.top - margins.bottom))
                    spaces.frames[ScrollCoordinateSpace.any] = container
                    if horizontal { spaces.frames[ScrollCoordinateSpace.horizontal] = container }
                    if vertical { spaces.frames[ScrollCoordinateSpace.vertical] = container }
                    return DrawingCoordinateSpaces.$current.withValue(spaces) {
                        guard let around = SafeArea.region else { return drawing.draw { child.items(in: place) } }
                        let within = around.moving(horizontally: horizontal, vertically: vertical)
                        return SafeArea.$region.withValue(within) { drawing.draw { child.items(in: place) } }
                    }
                }
                let limit = LayoutPoint(x: maxX, y: maxY)
                let movedPosition: LayoutPoint
                if case .id? = requested {
                    movedPosition = unclamped
                } else if let animated = shown?.position(movingTo: position) {
                    movedPosition = animated == position ? unclamped : animated
                    position = animated
                } else {
                    movedPosition = unclamped
                }
                var place = contentFrame(at: position)
                var contentItems = draw(at: place)
                if requested == nil, let displacement = shown?.displacement(limit: limit) {
                    shown?.displace(displacement)
                    position = clamp(LayoutPoint(x: movedPosition.x + displacement.x, y: movedPosition.y + displacement.y))
                    keepOffset(clamp(LayoutPoint(x: offset.x + displacement.x, y: offset.y + displacement.y)))
                    place = contentFrame(at: position)
                    contentItems = draw(at: place)
                }
                if case .id(let id) = requested,
                   let target = contentItems.lazy.compactMap({ scrollTargetFrame(for: id, in: $0) }).first {
                    let anchor = request?.position.wrappedValue.anchor ?? request?.anchor ?? _currentTransaction.scrollTargetAnchor ?? .topLeading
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
                    graphicsContentOffset: .init(x: x + stretch.x, y: y + stretch.y),
                    graphicsContentSize: .init(width: size.width, height: size.height),
                    graphicsContainerSize: .init(width: frame.width, height: frame.height))
                var shownGeometry = geometry
                if margins != EdgeInsets() || region != nil {
                    let insets = EdgeInsets(top: margins.top + along.top, leading: margins.leading + along.leading,
                                            bottom: margins.bottom + along.bottom, trailing: margins.trailing + along.trailing)
                    let across = margins.leading + margins.trailing, down = margins.top + margins.bottom
                    let container = CGSize(width: max(0, frame.width - across), height: max(0, frame.height - down))
                    shownGeometry.contentInsets = insets
                    shownGeometry.graphicsContentOffset = .init(x: x + stretch.x - insets.leading, y: y + stretch.y - insets.top)
                    shownGeometry.graphicsContentSize = .init(width: size.width - across, height: size.height - down)
                    shownGeometry.graphicsContainerSize = container
                    shownGeometry.visibleSize = CGSize(width: container.width + insets.leading + insets.trailing,
                                                       height: container.height + insets.top + insets.bottom)
                }
                updateGeometry(shownGeometry)
                if shown != nil, !lazyScroll.hasToldPhase, !settings.phaseObservers.isEmpty {
                    lazyScroll.hasToldPhase = true
                    let phase = lazyScroll.phase
                    report { settings.phaseObservers.forEach { $0(phase, phase, shownGeometry) } }
                }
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
                    if fromWheel { enter(phase == .active || phase == .discrete && lazyScroll.willRest ? .interacting : phase == .momentum || lazyScroll.willRest ? .decelerating
                                        : phase == .discrete ? .animating : .idle) }
                    defer { if fromWheel, phase == .discrete, !lazyScroll.willRest { enter(.idle) } }
                    let proposed = clamp(LayoutPoint(x: x - deltaX, y: y - deltaY))
                    let next: LayoutPoint
                    if fromWheel, !phase.isMoving, let settle {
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
                let wheel = HitRegion(id: identity, kind: .scroll,
                    scroll: { scroll($0, $1, phase: .discrete, fromWheel: false) },
                    wheel: { deltaX, deltaY, phase in
                        guard phase == .lines else { return scroll(deltaX, deltaY, phase: phase, fromWheel: true) }
                        let scale = settings.wheelLine / _ScrollSettings.wheelLine
                        return scroll(deltaX * scale, deltaY * scale, phase: .discrete, fromWheel: true)
                    })
                wheel.covered = LayoutInsets(top: safe.top, leading: safe.leading, bottom: safe.bottom + taken.height,
                                             trailing: safe.trailing + taken.width)
                wheel.scrollPosition = LayoutPoint(x: x + stretch.x, y: y + stretch.y)
                wheel.followWheel = { [weak lazyScroll] deltaX, deltaY, phase, time in
                    guard let lazyScroll else { return }
                    if phase.isMoving { lazyScroll.bounce.follow(LayoutPoint(x: -deltaX, y: -deltaY), at: time) }
                    // Fingers that leave it as it moves throw it: what is left of the movement comes next, if anything.
                    if phase == .discrete { lazyScroll.wasWheeled = deltaX != 0 || deltaY != 0 }
                    // A wheel does not say when it stops.
                    let isThrown = phase == .momentum || phase == .discrete || phase == .ended && lazyScroll.bounce.velocity(at: time) != .zero
                    lazyScroll.rest(at: isThrown ? time + 0.1 : nil)
                }
                wheel.holdsWheel = { [weak lazyScroll] in lazyScroll?.bounce.holdsWheel == true }
                wheel.overscroll = { [weak lazyScroll] deltaX, deltaY, phase, time in
                    guard let lazyScroll, !isDisabled else { return nil }
                    return lazyScroll.overscroll(
                        LayoutPoint(x: horizontal ? -deltaX : 0, y: vertical ? -deltaY : 0), phase, at: time, bounceAxes: bounceAxes,
                        position: current, limit: limit, scroll: { scroll(deltaX, deltaY, phase: phase, fromWheel: true) }, enter: enter)
                }
                if shown != nil { lazyScroll.onRest = { [weak lazyScroll] in
                    if lazyScroll?.wasWheeled == true { enter(.decelerating) }
                    lazyScroll?.wasWheeled = false
                    enter(.idle)
                } }
                wheel.isMoving = { [weak lazyScroll] in lazyScroll?.isMoving == true }
                let small = displayIdentity(identity)
                func item(_ rect: LayoutRect, _ content: DisplayListContent) -> DisplayListItem {
                    DisplayListItem(
                        frame: rect.origin, size: rect.size, version: DisplayVersion(value: 1), identity: small,
                        payload: 5, content: content)
                }
                var items = [hitItem(wheel, frame: reached, identity: small),
                             item(visible, settings.isClipDisabled ? .beginOpacity(1)
                                 : .beginClip(cornerRadius: 0, isEllipse: false))]
                items += contentItems
                items.append(item(visible, .endEffect))
                let showsAcross = showsIndicators && indicatorAxes.contains(.vertical) && maxY > 0
                let showsAlong = showsIndicators && indicatorAxes.contains(.horizontal) && maxX > 0
                let edges = barMargins(within: along)
                let breadth = gutter > 0 ? gutter : min(indicatorThickness, max(0, (showsAcross ? frame.width : frame.height) - 2))
                // It is at the edge of what shows, but as long as what is not covered.
                func add(_ bar: ScrollBar, _ number: UInt64, move: @escaping (Double) -> LayoutPoint) {
                    if isDisabled {
                        items += bar.items(item)
                    } else {
                        let thumbId = identity &* 1_140_071_481_932_319_8485 &+ number
                        let grab = bar.hasTrack ? bar.track : LayoutRect(
                            x: bar.isVertical ? bar.track.maxX + 2 - min(10, frame.width) : bar.track.minX,
                            y: bar.isVertical ? bar.track.minY : bar.track.maxY + 2 - min(10, frame.height),
                            width: bar.isVertical ? min(10, frame.width) : bar.track.width,
                            height: bar.isVertical ? bar.track.height : min(10, frame.height))
                        let region = HitRegion(id: thumbId, kind: .drag, pressing: { [weak lazyScroll] isPressed in
                            guard let lazyScroll else { return }
                            if bar.isVertical {
                                lazyScroll.verticalBarGrabOffset = nil
                                guard lazyScroll.draggedVerticalBar != isPressed else { return }
                                lazyScroll.draggedVerticalBar = isPressed
                            } else {
                                lazyScroll.horizontalBarGrabOffset = nil
                                guard lazyScroll.draggedHorizontalBar != isPressed else { return }
                                lazyScroll.draggedHorizontalBar = isPressed
                            }
                            lazyScroll.invalidateBar()
                        }, drag: { point, _ in
                            let place = bar.isVertical ? point.y : point.x
                            let grabOffset: Double
                            if bar.isVertical {
                                if let existing = lazyScroll.verticalBarGrabOffset {
                                    grabOffset = existing
                                } else {
                                    let computed = bar.grabOffset(at: place)
                                    lazyScroll.verticalBarGrabOffset = computed
                                    grabOffset = computed
                                }
                            } else {
                                if let existing = lazyScroll.horizontalBarGrabOffset {
                                    grabOffset = existing
                                } else {
                                    let computed = bar.grabOffset(at: place)
                                    lazyScroll.horizontalBarGrabOffset = computed
                                    grabOffset = computed
                                }
                            }
                            let next = clamp(move(bar.position(at: place, grabOffset: grabOffset)))
                            guard next != current else { return }
                            lazyScroll.bounce.cancel()
                            onScroll(next)
                            if let binding = request?.position, !binding.wrappedValue.isPositionedByUser {
                                binding.wrappedValue = .positionedByUser
                            }
                        })
                        let hoverId = thumbId &+ 100
                        let hoverRegion = HitRegion(id: hoverId, kind: .hover, hover: { [weak lazyScroll] point, _ in
                            guard let lazyScroll else { return }
                            let inside = point != nil
                            if bar.isVertical {
                                guard lazyScroll.hoveredVerticalBar != inside else { return }
                                lazyScroll.hoveredVerticalBar = inside
                            } else {
                                guard lazyScroll.hoveredHorizontalBar != inside else { return }
                                lazyScroll.hoveredHorizontalBar = inside
                            }
                            lazyScroll.invalidateBar()
                        })
                        items += inside(hitItem(hoverRegion, frame: grab, identity: displayIdentity(hoverId)),
                                        inside(hitItem(region, frame: grab, identity: displayIdentity(thumbId)), bar.items(item)))
                    }
                }
                let gap = gutter > 0 ? 0 : 2.0
                if showsAcross {
                    let track = LayoutRect(x: reached.maxX - edges.trailing - gap - breadth, y: frame.minY + edges.top, width: breadth,
                                           height: max(0, frame.height - edges.top - edges.bottom))
                    add(ScrollBar(isVertical: true, track: track, proportion: (frame.height - abs(stretch.y) + along.vertical) / (size.height + along.vertical), position: y / maxY,
                                  hasTrack: gutter > 0, showsTrack: !settings.hidesBarStrip, isDark: isDark,
                                  isHovered: lazyScroll.hoveredVerticalBar, isDragged: lazyScroll.draggedVerticalBar), 1) { LayoutPoint(x: x, y: $0 * maxY) }
                }
                if showsAcross && showsAlong && gutter > 0 && !settings.hidesBarStrip {
                    items.append(item(LayoutRect(x: reached.maxX - edges.trailing - gutter, y: reached.maxY - edges.bottom - gutter,
                                                 width: gutter, height: gutter), ScrollBar.corner(isDark: isDark)))
                }
                if showsAlong {
                    let track = LayoutRect(x: frame.minX + edges.leading, y: reached.maxY - edges.bottom - gap - breadth,
                                           width: max(0, frame.width - edges.leading - edges.trailing), height: breadth)
                    add(ScrollBar(isVertical: false, track: track, proportion: (frame.width - abs(stretch.x) + along.horizontal) / (size.width + along.horizontal), position: x / maxX,
                                  hasTrack: gutter > 0, showsTrack: !settings.hidesBarStrip, isDark: isDark,
                                  isHovered: lazyScroll.hoveredHorizontalBar, isDragged: lazyScroll.draggedHorizontalBar), 2) { LayoutPoint(x: $0 * maxX, y: y) }
                }
                var details = _AccessibilityDetails()
                details.role = .scrollArea
                details.scroll = { edge in
                    let (across, down): (Double, Double) = switch edge {
                    case .top: (0, 1)
                    case .bottom: (0, -1)
                    case .leading: (1, 0)
                    case .trailing: (-1, 0)
                    }
                    _ = scroll(across * frame.width, down * frame.height, phase: .discrete, fromWheel: false)
                }
                return items.described(by: _AccessibilityScope(identity: small, details: details, children: .contained), in: whole)
            })
        // The room around it does not depend on what it holds.
        node.spacingSource = .standard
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
/// built on it: a page under another one is still there, with its tasks, and sees what changes
/// [O: mini app with `navigationDestination(isPresented:)`].
public struct _PageModifier: _RemoveGlobalActorIsolation, ViewModifier {
    public var isActive: Bool
    public var keepsLifecycle: Bool = true

    /// Where the page was drawn the last time it could be seen.
    private final class LastPlace { var frame: LayoutRect? }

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
        let last = LastPlace()
        wrapNode(&outputs, owner: inputs.owner) { child in
            let modifier = value.value
            let isActive = modifier.isActive
            let keepsLifecycle = modifier.keepsLifecycle
            return LayoutEngineBox(
                priority: child.priority,
                measure: { isActive ? child.size($0) : .zero },
                draw: { frame in
                    if isActive {
                        last.frame = frame
                        return child.items(in: frame)
                    }
                    guard keepsLifecycle else { return [] }
                    // Where it was, so that it is not laid out again for being covered.
                    return last.frame.map { child.items(in: $0).filter(\.isLifecycleMarker) } ?? []
                })
        }
        return outputs
    }
}

@_spi(Host) public typealias _ScrollTargetResolver = (
    _ proposed: LayoutPoint, _ movement: LayoutPoint, _ geometry: ScrollGeometry, _ targets: [LayoutRect]
) -> LayoutPoint

nonisolated extension View {
    nonisolated public func _scrollable(
        _ axes: Axis.Set, showsIndicators: Bool, offset: LayoutPoint, isDisabled: Bool = false,
        indicatorAxes: Axis.Set = [.horizontal, .vertical], onScroll: @escaping (LayoutPoint) -> Void
    ) -> ModifiedContent<Self, _ScrollModifier> {
        modifier(_ScrollModifier(axes: axes, showsIndicators: showsIndicators, offset: offset, onScroll: onScroll,
                                 isDisabled: isDisabled, indicatorAxes: indicatorAxes))
    }

    @_spi(Host) nonisolated public func _scrollable(
        _ axes: Axis.Set, showsIndicators: Bool, position: Binding<LayoutPoint>, isDisabled: Bool,
        indicatorAxes: Axis.Set, hasBar: Bool = true, bounceAxes: Axis.Set = [], settle: _ScrollTargetResolver?
    ) -> ModifiedContent<Self, _ScrollModifier> {
        modifier(_ScrollModifier(axes: axes, showsIndicators: showsIndicators, offset: .zero,
                                 onScroll: { position.wrappedValue = $0 }, isDisabled: isDisabled,
                                 indicatorAxes: indicatorAxes, settle: settle, position: position, hasBar: hasBar, bounceAxes: bounceAxes))
    }

    nonisolated public func _page(isActive: Bool, keepsLifecycle: Bool = true) -> ModifiedContent<Self, _PageModifier> {
        modifier(_PageModifier(isActive: isActive, keepsLifecycle: keepsLifecycle))
    }
}

/// Hands the wheel and trackpad scrolling over its view to `handler`, which says whether it used it; what it does not
/// use goes on to the views around it, such as the scroll view that holds this one.
public struct _ScrollWheelModifier: _RemoveGlobalActorIsolation, ViewModifier {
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

nonisolated extension View {
    /// Hands the scrolling over this view to `handler`, which returns whether it used it.
    nonisolated public func _onScrollWheel(
        _ handler: @escaping (_ deltaX: Double, _ deltaY: Double) -> Bool
    ) -> ModifiedContent<Self, _ScrollWheelModifier> {
        modifier(_ScrollWheelModifier(handler: handler))
    }
}

/// The content of a scroll view: several views go one above another, whatever the axis that scrolls.
@_spi(Host) public struct _ScrolledContent<Content: View>: _RemoveGlobalActorIsolation, View {
    public typealias Body = Never

    let content: Content

    @_spi(Host) public init(content: Content) {
        self.content = content
    }

    public var body: Never {
        fatalError("_ScrolledContent.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(view: _GraphValue<_ScrolledContent>, inputs: _ViewInputs) -> _ViewOutputs {
        inputs.asOneRow(inputs.arranging(
            Content.self, as: .column(spacing: { nil }, alignment: { .center }), isAlone: true
        ) { Content._makeView(view: view[\.content], inputs: $0) })
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<_ScrolledContent>, inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}
