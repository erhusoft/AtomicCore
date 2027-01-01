import AtomicGraph
import Foundation
import struct AtomicGraphics.CGPoint

/// Whether a scroll event is a complete wheel step or part of a trackpad gesture.
/// What a movement of the wheel is part of: nothing, the lines of a wheel with notches, given as those of a scroll view, the fingers on a trackpad, which leave it at `ended`, or what is
/// left of the movement once they left.
@_spi(Host) public enum _ScrollWheelPhase {
    case discrete, lines, active, ended, momentum, momentumEnded

    var isMoving: Bool { self == .active || self == .momentum }
}

/// What a secondary click asks for.
@_spi(Host) public enum SecondaryClick {
    case menu([_MenuEntry])
    case textInput
}

/// What the host remembers between pointer events.
struct PointerState {
    /// The views that hear whether the keyboard is inside them, while it is.
    var focusScopes: [HitRegion] = []
    /// The trackpad gestures under way, even once nobody listens to them any more.
    var trackpad: Set<_TrackpadGestureKind> = []
    var gestureSessions: [GestureSession] = []
    var longPress: (region: HitRegion, origin: LayoutPoint, deadline: Double, distance: Double)?
    /// The region the pointer went down on.
    var pressed: (id: UInt64, tap: TapRecognizer)?
    /// Whether the region it went down on follows the pointer in a loop of its own.
    var tracksPointer = false
    /// For a translating drag, measures displacement in the coordinate system at pointer down.
    var dragTranslation: ((LayoutPoint) -> LayoutPoint)?
    /// The button held down, and whether the pointer is over it.
    var held: (region: HitRegion, isInside: Bool)?
    /// When the button held down runs its action again, if it does, and whether it has.
    var repetition: (deadline: Double?, hasRepeated: Bool)?
    /// The last tap, to count consecutive ones.
    var lastTap: (id: UInt64, time: Double, count: Int)?
    /// A tap that has ended one way, waiting for the time another way it prefers can no longer end.
    var pendingTap: (id: UInt64, fire: () -> Void, deadline: Double)?
    /// The region that has the keyboard, as it was when last seen.
    var focused: HitRegion?
    /// What the state tied to each text input asked for the last time.
    var requested: [UInt64: Bool] = [:]
    /// The characters that follow the pointer until it is released.
    var selecting: UInt64?
    /// The last press on characters, to count consecutive ones.
    var lastClick: (id: UInt64, time: Double, count: Int)?
    /// Where the pointer is while it is over the drawing.
    var hoverPoint: LayoutPoint?
    /// The regions it is over, as they were when last seen.
    var hovered: [HitRegion] = []
    /// How many times in a row drawing alone has changed them.
    var hoverChanges = 0
    /// Last display list items and hover point evaluated by `updateHover`.
    var lastHoverItems: [DisplayListItem]?
    var lastHoverPoint: LayoutPoint?
    /// The view the pointer went down on that can be dragged, and where.
    var dragSource: DragSource?
    /// What is being dragged from it, once the pointer has moved far enough.
    var dragging: _DragPayload?
    /// Whether the platform has just taken the drag that began.
    var isCarried = false
    /// The drop target under a drag that accepts it.
    var dropOver: HitRegion?
}

/// A press that may become a drag.
struct DragSource {
    let region: HitRegion
    let origin: LayoutPoint
    let time: Double
    /// How far the pointer goes before it is a drag, and how long it may be still for any movement to be one.
    var travel: Double
    var patience = Double.infinity

    /// The numbers are those of SwiftUI on a Mac [O].
    init?(_ region: HitRegion, pressing pressed: HitRegion, at origin: LayoutPoint, time: Double) {
        self.region = region
        self.origin = origin
        self.time = time
        switch pressed.kind {
        case .dragSource: travel = 1
        // A row of a list is chosen by a press. What is a control is for nothing else.
        case .press where !pressed.isControl: travel = 5
        // It is still a tap for a while.
        case .tap: (travel, patience) = (44, 0.75)
        default: return nil
        }
        if region.dragRow != nil { (travel, patience) = (5, .infinity) }
    }

    func isDrag(to point: LayoutPoint, at time: Double) -> Bool {
        // A row goes sooner up or down.
        if region.dragRow != nil { return abs(point.x - origin.x) >= travel || abs(point.y - origin.y) >= travel - 1 }
        let distance = origin.squaredDistance(to: point)
        return distance >= travel * travel || distance >= 1 && time - self.time >= patience
    }
}

extension GraphHost {
    /// Whether the pointer is held on a control that follows it in a loop of its own, as the Mac's slider does: a
    /// release that is already waiting is sent before the views are updated for the press.
    @_spi(Host) public var isTrackingPointer: Bool { pointerState.pressed != nil && pointerState.tracksPointer }

    /// Delivers a pointer event, in the coordinates of the drawing, to the region under it. The host must have been
    /// rendered; render again afterwards to see what an action changed.
    ///
    /// - Returns: Whether anything was told about it.
    @discardableResult
    @_spi(Host) public func send(_ event: PointerEvent) -> Bool {
        let regions = hitRegions()
        let native = sendLegacyPointer(event, regions: regions)
        if pointerState.isCarried {
            // Nothing here hears where the pointer is released.
            pointerState.isCarried = false
            _ = cancelGestureInteractions()
            return true
        }
        return sendGesturePointer(event, regions: regions) || native
    }

    private func sendLegacyPointer(_ event: PointerEvent, regions: [PlacedRegion]) -> Bool {
        /// The pressed region as it is drawn now: it may have moved or gone since the press.
        func pressedRegion() -> PlacedRegion? {
            guard let id = pointerState.pressed?.id else { return nil }
            return regions.last { $0.region.id == id && $0.takesPresses }
        }
        func update(_ body: () -> Void) {
            Update.begin()
            body()
            Update.end()
        }

        /// Tells the held button whether the pointer is over it, when that changes.
        func hold(_ isInside: Bool, at time: Double? = nil) -> Bool {
            guard let held = pointerState.held, held.isInside != isInside else { return false }
            pointerState.held?.isInside = isInside
            if held.region.repeats {
                pointerState.repetition = (isInside ? time.map { $0 + Self.repeatDelay } : nil, pointerState.repetition?.hasRepeated ?? false)
            }
            let current = regions.last { $0.region.id == held.region.id && $0.region.kind == held.region.kind }?.region ?? held.region
            update { current.pressing(isInside) }
            return true
        }

        switch event {
        case let .down(point, time):
            // A tap that waits ends now if its time is up.
            let flushed = firePendingTap(at: time)
            // A release may have been lost.
            let cancelled = cancelLongPress() || flushed
            let released = hold(false) || cancelled
            pointerState.held = nil
            pointerState.pressed = nil
            pointerState.dragTranslation = nil
            pointerState.selecting = nil
            pointerState.dragSource = nil
            pointerState.dragging = nil
            _ = leaveDropTarget(in: regions)
            // The last item drawn is in front, unless a gesture of high priority around it takes the press first. A
            // barrier hides what was drawn before it.
            let reachable = pressed(at: point, in: regions)
            let hit = primaryGestureRegion(in: reachable)
            var told = setFocus(focusTarget(pressing: hit, in: regions), among: regions, fromPointer: true) || released
            if let pending = pointerState.pendingTap, pending.id != hit?.region.id {
                // Pressing elsewhere is not another tap of the one that waits.
                told = firePendingTap(at: .infinity) || told
            }
            if let hit {
                var tap = TapRecognizer()
                tap.process(event)
                pointerState.pressed = (hit.region.id, tap)
                pointerState.tracksPointer = hit.region.kind == .drag && hit.region.tracksPointer
                if case let .longPress(duration, distance) = hit.region.kind,
                   duration.isFinite, distance.isFinite, time.isFinite {
                    pointerState.longPress = (hit.region, point, time + max(0, duration), max(0, distance))
                    update { hit.region.pressing(true) }
                    told = true
                    _ = advanceLongPress(at: time)
                }
                if hit.region.kind == .press || hit.region.kind == .option {
                    pointerState.held = (hit.region, false)
                    pointerState.repetition = nil
                    told = hold(true, at: time)
                }
                if hit.region.kind == .drag {
                    if hit.region.usesDragTranslation {
                        let start = hit.local(point)
                        pointerState.dragTranslation = { point in
                            let local = hit.local(point)
                            return LayoutPoint(x: local.x - start.x, y: local.y - start.y)
                        }
                    }
                    update { hit.region.pressing(true) }
                    update { (hit.region.dragStart ?? hit.region.drag)(hit.relative(point), hit.item.size) }
                    told = true
                }
                switch hit.region.kind {
                case .dragSource, .press, .tap:
                    // A press inside what can be dragged is its own until it moves away.
                    if let source = reachable.last(where: { $0.region.kind == .dragSource }) {
                        pointerState.dragSource = DragSource(source.region, pressing: hit.region, at: point, time: time)
                    }
                default: break
                }
                if hit.region.kind == .textInput,
                   let characters = regions.last(where: { $0.region.kind == .caret && $0.visible(point) }) {
                    var clicks = 1
                    if let last = pointerState.lastClick, last.id == characters.region.id, time - last.time <= 0.5 {
                        clicks = last.count + 1
                    }
                    pointerState.lastClick = (characters.region.id, time, clicks)
                    pointerState.selecting = characters.region.id
                    update { characters.region.caret(characters.relative(point), clicks) }
                    told = true
                }
            }
            return told
        case let .move(point, time):
            if let source = pointerState.dragSource {
                if pointerState.dragging == nil {
                    // A press that hardly moves is not a drag.
                    guard source.isDrag(to: point, at: time) else { return false }
                    let carried = carried(from: source.region, in: regions)
                    guard !carried.isEmpty else {
                        pointerState.dragSource = nil
                        return false
                    }
                    let payload = _DragPayload(items: carried.flatMap(\.payload.items))
                    pointerState.dragging = payload
                    // It is no longer a click of the button the press started on.
                    _ = hold(false)
                    pointerState.held = nil
                    pointerState.pressed = nil
                    if let beginDrag, let placed = regions.last(where: { $0.region.id == source.region.id && $0.region.kind == .dragSource }),
                       beginDrag(session(carrying: carried, from: placed)) {
                        pointerState.dragSource = nil
                        pointerState.dragging = nil
                        pointerState.dragTranslation = nil
                        pointerState.isCarried = true
                        return true
                    }
                }
                if let payload = pointerState.dragging {
                    _ = dragOver(payload, at: point, in: regions)
                    return true
                }
            }
            if pointerState.longPress != nil {
                if longPressMovedTooFar(point) { return cancelLongPress() }
                return advanceLongPress(at: time)
            }
            pointerState.pressed?.tap.process(event)
            if let id = pointerState.selecting,
               let characters = regions.last(where: { $0.region.id == id && $0.region.kind == .caret }) {
                update { characters.region.caret(characters.relative(point), 0) }
                return true
            }
            if let held = pointerState.held {
                return hold(regions.last { $0.region.id == held.region.id && $0.region.kind == held.region.kind }.map { $0.contains(point) } ?? false, at: time)
            }
            guard let current = pressedRegion(), current.region.kind == .drag else { return false }
            let position = pointerState.dragTranslation?(point) ?? current.relative(point)
            update { current.region.drag(position, current.item.size) }
            return true
        case let .up(point, time):
            let translation = pointerState.dragTranslation?(point)
            pointerState.dragTranslation = nil
            if let payload = pointerState.dragging {
                pointerState.dragSource = nil
                pointerState.dragging = nil
                pointerState.pressed = nil
                _ = drop(payload, at: point, in: regions)
                return true
            }
            pointerState.dragSource = nil
            var longPressChanged = false
            if pointerState.longPress != nil {
                if !longPressMovedTooFar(point) { longPressChanged = advanceLongPress(at: time) }
                longPressChanged = cancelLongPress() || longPressChanged
            }
            pointerState.pressed?.tap.process(event)
            let current = pressedRegion()
            let recognized = pointerState.pressed?.tap.recognized ?? false
            pointerState.pressed = nil
            pointerState.selecting = nil
            let released = hold(false) || longPressChanged
            pointerState.held = nil
            let hasRepeated = pointerState.repetition?.hasRepeated == true
            pointerState.repetition = nil
            guard let current else { return released }
            let (item, region) = (current.item, current.region)
            switch region.kind {
            case .drag:
                update { region.drag(translation ?? current.relative(point), item.size) }
                update { region.pressing(false) }
                return true
            case .longPress:
                return released
            case .textInput:
                return false
            case .cursor, .recognizedGesture, .scroll, .caret, .contextMenu, .hover, .scrollTarget, .focusable, .keyInput, .windowActivation, .scopeEnd,
                 .contentShape, .disabled, .help, .dragSource, .dragPart, .dropTarget:
                return false
            case .press, .option, .barrier:
                // One that ran while it was held does not run again.
                guard current.contains(point), !hasRepeated else { return released }
            case .tap:
                guard recognized, current.contains(point) else { return false }
                var taps = 1
                if let last = pointerState.lastTap, last.id == region.id, time - last.time <= 0.5 {
                    taps = last.count + 1
                }
                // Include stacked `.onTapGesture(count:)` modifiers at the same point (innermost first) so a
                // higher-count tap on the same view can fall back to lower-count taps when fewer clicks arrive.
                var alternatives = region.tapAlternatives
                let stacked = pressed(at: point, in: regions).reversed()
                var passedCurrent = false
                for candidate in stacked {
                    if candidate.region.id == region.id { passedCurrent = true; continue }
                    guard passedCurrent else { continue }
                    if case .tap = candidate.region.kind, candidate.region.priority == region.priority {
                        alternatives += candidate.region.tapAlternatives
                    } else if candidate.region.kind == .press || candidate.region.kind == .option || candidate.region.kind == .drag {
                        break
                    }
                }
                guard let index = alternatives.firstIndex(where: { $0.count == taps }) else {
                    // More taps may end it another way.
                    let more = alternatives.contains { $0.count > taps }
                    pointerState.lastTap = more ? (region.id, time, taps) : nil
                    return false
                }
                if alternatives[..<index].contains(where: { $0.count > taps }) {
                    // A way it prefers needs more taps: this one waits until they can no longer come.
                    pointerState.lastTap = (region.id, time, taps)
                    pointerState.pendingTap = (region.id, alternatives[index].fire, time + 0.5)
                    return true
                }
                pointerState.lastTap = nil
                pointerState.pendingTap = nil
                let together = pressed(at: point, in: regions).reversed().filter {
                    $0.region.priority == .simultaneous && $0.region.id != region.id && $0.region.kind == .tap(count: 1)
                }
                update {
                    alternatives[index].fire()
                    for other in together { other.region.tapAlternatives.first { $0.count == 1 }?.fire() }
                }
                return true
            }
            // The gestures that run together with the one that won: single taps around the point, in front of any
            // barrier, from the innermost out.
            let together = pressed(at: point, in: regions).reversed().filter {
                $0.region.priority == .simultaneous && $0.region.id != region.id && $0.region.kind == .tap(count: 1)
            }
            update {
                region.action()
                for other in together { other.region.action() }
            }
            return true
        }
    }

    /// The next pending recognition time, in the same clock as pointer events.
    /// When a long press, or a tap that waits for more taps, is next due.
    @_spi(Host) public var longPressDeadline: Double? {
        // One with no end only waits for the pointer to go down again.
        let deadlines = pointerState.gestureSessions.compactMap { $0.runner.deadline() }.filter(\.isFinite)
        return (deadlines + [pointerState.repetition?.deadline, pointerState.longPress?.deadline, pointerState.pendingTap?.deadline].compactMap { $0 }).min()
    }

    /// How long a button is held before it runs its action again and again, and how often it does, as those of AppKit.
    private static let repeatDelay = 0.4, repeatInterval = 0.075

    /// Runs the action of the button held down, if its time has come.
    private func repeatAction(at time: Double) -> Bool {
        guard let deadline = pointerState.repetition?.deadline, time >= deadline else { return false }
        guard let held = pointerState.held,
              let region = hitRegions().last(where: { $0.region.id == held.region.id && $0.region.kind == held.region.kind })?.region,
              region.repeats else {
            pointerState.repetition?.deadline = nil
            return false
        }
        // Those that there was no time for are left out.
        let next = deadline + Self.repeatInterval
        pointerState.repetition = (next > time ? next : time + Self.repeatInterval, true)
        Update.begin()
        region.action()
        Update.end()
        return true
    }

    /// Ends the tap that waits, if its time is up at `time`.
    private func firePendingTap(at time: Double) -> Bool {
        guard let pending = pointerState.pendingTap, time >= pending.deadline else { return false }
        pointerState.pendingTap = nil
        if pointerState.lastTap?.id == pending.id { pointerState.lastTap = nil }
        Update.begin()
        pending.fire()
        Update.end()
        return true
    }

    /// Cancels a pending press and balances its pressing callback.
    @discardableResult
    @_spi(Host) public func cancelLongPress() -> Bool {
        guard let pending = pointerState.longPress else { return false }
        pointerState.longPress = nil
        Update.begin()
        pending.region.pressing(false)
        Update.end()
        return true
    }

    private func longPressMovedTooFar(_ point: LayoutPoint) -> Bool {
        guard let pending = pointerState.longPress else { return false }
        return point.squaredDistance(to: pending.origin) > pending.distance * pending.distance
    }

    /// Advances a stationary press. The platform schedules this without requiring pointer movement.
    @discardableResult
    @_spi(Host) public func advanceLongPress(at time: Double) -> Bool {
        let recognized = advanceGestureSessions(at: time)
        let repeated = repeatAction(at: time)
        let tapped = firePendingTap(at: time) || recognized || repeated
        guard let pending = pointerState.longPress else { return tapped }
        guard let current = hitRegions().last(where: { $0.region.id == pending.region.id }),
              current.region.kind == pending.region.kind else { return cancelLongPress() || tapped }
        guard time.isFinite, time >= pending.deadline else { return tapped }
        pointerState.longPress = nil
        Update.begin()
        current.region.pressing(false)
        current.region.action()
        Update.end()
        return true
    }

    private func primaryGestureRegion(in regions: [PlacedRegion]) -> PlacedRegion? {
        regions.last { $0.region.priority == .high }
            ?? regions.last { $0.region.priority == .normal }
            ?? regions.last
    }

    private func updateGestureSessions(_ body: (inout [GestureSession], inout [() -> Void]) -> Bool) -> Bool {
        var sessions = pointerState.gestureSessions
        var actions: [() -> Void] = []
        let tookEvent = body(&sessions, &actions)
        sessions.removeAll { session in
            session.runner.finished() || (session.pointer == nil && session.trackpad.isEmpty && session.runner.deadline() == nil)
        }
        pointerState.gestureSessions = sessions
        guard !actions.isEmpty else { return tookEvent }
        Update.begin()
        for action in actions { action() }
        Update.end()
        return true
    }

    private func sendGesturePointer(_ event: PointerEvent, regions: [PlacedRegion]) -> Bool {
        updateGestureSessions { sessions, actions in
            switch event {
            case let .down(point, time):
                // What a barrier covers hears nothing, however it recognizes its gestures.
                let under = pressed(at: point, in: regions)
                let primary = primaryGestureRegion(in: under)
                let targets = under.reversed().filter {
                    $0.region.gestureFactory != nil && ($0.region.id == primary?.region.id || $0.region.priority == .simultaneous)
                }
                for index in sessions.indices {
                    let id = sessions[index].id
                    if sessions[index].pointer != nil {
                        actions += sessions[index].cancelPointer()
                        if sessions[index].trackpad.isEmpty { actions += sessions[index].cancel() }
                    }
                    let canContinue = targets.contains { $0.region.id == id }
                    actions += sessions[index].runner.step(.clock(canContinue ? time : .infinity))
                }
                sessions.removeAll { $0.runner.finished() }
                for target in targets {
                    guard let factory = target.region.gestureFactory else { continue }
                    let id = target.region.id
                    let index = sessions.firstIndex { $0.id == id } ?? sessions.endIndex
                    if index == sessions.endIndex { sessions.append(GestureSession(id: id, runner: factory.make())) }
                    let pointer = GesturePointerSequence(start: point, convert: target.gestureLocation, current: point, time: time)
                    sessions[index].pointer = pointer
                    actions += sessions[index].runner.step(pointer.event(.began, inside: true))
                }
                // A pending press or multi-tap still needs the host to schedule its deadline.
                return !targets.isEmpty

            case .move, .up:
                let phase: _SpatialPointerPhase
                let point: LayoutPoint
                let time: Double
                switch event {
                case let .move(location, timestamp): (point, time, phase) = (location, timestamp, .changed)
                case let .up(location, timestamp): (point, time, phase) = (location, timestamp, .ended)
                case .down: return false
                }
                var tookEvent = false
                for index in sessions.indices {
                    guard var pointer = sessions[index].pointer else { continue }
                    let id = sessions[index].id
                    guard let current = regions.last(where: { $0.region.id == id && $0.item.allowsHitTesting }) else {
                        actions += sessions[index].cancel()
                        continue
                    }
                    tookEvent = true
                    pointer.current = point
                    pointer.time = time
                    sessions[index].pointer = phase == .ended ? nil : pointer
                    actions += sessions[index].runner.step(pointer.event(phase, inside: current.visible(point)))
                }
                return tookEvent
            }
        }
    }

    private func sendGestureTrackpad(
        _ kind: _TrackpadGestureKind, at point: LayoutPoint, phase: _TrackpadGesturePhase, delta: Double, time: Double,
        starting: Bool, targets: [PlacedRegion], regions: [PlacedRegion]
    ) -> Bool {
        updateGestureSessions { sessions, actions in
            if starting {
                for target in targets {
                    guard let factory = target.region.gestureFactory else { continue }
                    let id = target.region.id
                    let index = sessions.firstIndex { $0.id == id } ?? sessions.endIndex
                    if index == sessions.endIndex { sessions.append(GestureSession(id: id, runner: factory.make())) }
                    let start = target.relative(point), size = target.item.size
                    sessions[index].trackpad[kind] = TrackpadStart(
                        location: start, anchor: UnitPoint(x: size.width > 0 ? start.x / size.width : 0,
                                                           y: size.height > 0 ? start.y / size.height : 0))
                }
            }
            var tookEvent = false
            for index in sessions.indices {
                guard let start = sessions[index].trackpad[kind] else { continue }
                let id = sessions[index].id
                guard regions.contains(where: { $0.region.id == id && $0.item.allowsHitTesting }) else {
                    actions += sessions[index].cancel()
                    continue
                }
                tookEvent = true
                if phase == .ended || phase == .cancelled { sessions[index].trackpad[kind] = nil }
                actions += sessions[index].runner.step(.trackpad(TrackpadEvent(
                    kind: kind, phase: phase, delta: delta, time: time,
                    startLocation: start.location, startAnchor: start.anchor)))
            }
            return tookEvent
        }
    }

    private func advanceGestureSessions(at time: Double) -> Bool {
        guard !pointerState.gestureSessions.isEmpty else { return false }
        let regions = hitRegions()
        return updateGestureSessions { sessions, actions in
            for index in sessions.indices {
                let id = sessions[index].id
                if regions.contains(where: { $0.region.id == id && $0.item.allowsHitTesting }) {
                    if let deadline = sessions[index].runner.deadline(), time >= deadline {
                        actions += sessions[index].runner.step(.clock(time))
                    }
                } else {
                    actions += sessions[index].cancel()
                }
            }
            return false
        }
    }

    /// Cancels interactions when the host loses activation.
    @_spi(Host) public func cancelGestureInteractions() -> Bool {
        pointerState.trackpad.removeAll()
        return updateGestureSessions { sessions, actions in
            for index in sessions.indices { actions += sessions[index].cancel() }
            sessions.removeAll()
            return false
        }
    }

    /// Tells the views under the pointer where it is, and those it has left that it is gone. `nil` means that it is
    /// over none of them.
    ///
    /// - Returns: Whether any view was told.
    @discardableResult
    @_spi(Host) public func send(hoverAt point: LayoutPoint?) -> Bool {
        pointerState.hoverPoint = point
        pointerState.hoverChanges = 0
        return updateHover(moved: true)
    }

    /// Tells the views that have come under or gone from under a pointer that has not moved. Call it after rendering.
    ///
    /// - Returns: Whether any view was told.
    @discardableResult
    @_spi(Host) public func reconcileHover() -> Bool {
        updateHover(moved: false)
    }

    private func updateHover(moved: Bool) -> Bool {
        guard pointerState.hoverPoint != nil || !pointerState.hovered.isEmpty else { return false }
        let currentItems = readRootOutput(for: DisplayListOutputKey.self)?.items ?? []
        if !moved, let lastItems = pointerState.lastHoverItems,
           lastItems.hasSameStorage(as: currentItems),
           pointerState.lastHoverPoint == pointerState.hoverPoint {
            return false
        }
        pointerState.lastHoverItems = currentItems
        pointerState.lastHoverPoint = pointerState.hoverPoint
        let regions = hitRegions()
        let inside: [PlacedRegion] = pointerState.hoverPoint.map { point in
            let under = regions.filter { $0.region.kind == .hover && $0.visible(point) }
            return under.isEmpty ? [] : under.filter(reach(at: point, isHovering: true).reaches)
        } ?? []
        var calls: [() -> Void] = []
        for old in pointerState.hovered where !inside.contains(where: { $0.region.id == old.id }) {
            let current = regions.last { $0.region.id == old.id && $0.region.kind == .hover }?.region ?? old
            calls.append { current.hover(nil, true) }
        }
        for placed in inside {
            let entered = !pointerState.hovered.contains { $0.id == placed.region.id }
            guard entered || moved, let point = pointerState.hoverPoint else { continue }
            let place = placed.gestureLocation(point, in: placed.region.hoverSpace)
            calls.append { placed.region.hover(place, entered) }
        }
        // A view that moves away from under the pointer because it is over it, and back, would do so for ever. After
        // a few changes with nothing quiet in between, it is left as it is until the pointer moves.
        if !moved {
            if calls.isEmpty {
                pointerState.hoverChanges = 0
            } else {
                guard pointerState.hoverChanges < 4 else { return false }
                pointerState.hoverChanges += 1
            }
        }
        pointerState.hovered = inside.map(\.region)
        guard !calls.isEmpty else { return false }
        Update.begin()
        for call in calls { call() }
        Update.end()
        return true
    }

    /// A magnify delta is relative to the preceding event. A rotation delta is in degrees.
    /// Each sequence stays with the regions that were under the pointer at its start.
    @discardableResult
    @_spi(Host) public func send(
        trackpad kind: _TrackpadGestureKind, at point: LayoutPoint, delta: Double, phase: _TrackpadGesturePhase,
        time: Double = ProcessInfo.processInfo.systemUptime
    ) -> Bool {
        guard delta.isFinite else { return false }
        let regions = hitRegions()
        let hearing = regions.filter { $0.region.gestureFactory?.inputs.trackpad.contains(kind) == true && $0.visible(point) }
        let visible = hearing.isEmpty ? [] : hearing.filter(reach(at: point).reaches)
        let primary = primaryGestureRegion(in: visible)
        let targets = visible.reversed().filter { $0.region.id == primary?.region.id || $0.region.priority == .simultaneous }
        let isOver = phase == .ended || phase == .cancelled
        let starting = phase == .began || (phase == .changed && !pointerState.trackpad.contains(kind))
        if isOver { pointerState.trackpad.remove(kind) } else { pointerState.trackpad.insert(kind) }
        return sendGestureTrackpad(kind, at: point, phase: phase, delta: delta, time: time, starting: starting,
                                   targets: targets, regions: regions)
    }

    @_spi(Host) public func cursor(at point: LayoutPoint) -> _PointerCursor {
        for hit in hitRegions().reversed() where hit.visible(point) {
            switch hit.region.kind {
            case let .cursor(cursor): return cursor
            case .textInput, .caret: return .iBeam
            case .barrier: return .arrow
            default: continue
            }
        }
        return .arrow
    }

    /// What a secondary click at `point` is for: the menu of a view, or else the text input there, which takes the
    /// keyboard so that the host can offer to edit it.
    @_spi(Host) public func secondaryClick(at point: LayoutPoint) -> SecondaryClick? {
        let regions = hitRegions()
        let reach = reach(at: point)
        let menu = regions.lastIndex { $0.region.kind == .contextMenu && reach.reaches($0) }
        // A text input inside a view with a menu keeps its own.
        if let front = regions.lastIndex(where: { $0.takesPresses && reach.reaches($0) }),
           regions[front].region.kind == .textInput, front > menu ?? -1 {
            setFocus(regions[front].region, among: regions, fromPointer: true)
            return .textInput
        }
        guard let menu else { return nil }
        let items = regions[menu].region.menu()
        return items.isEmpty ? nil : .menu(items)
    }

    /// Scrolls what is under `point` by a movement of its content, in the coordinates of the drawing: a negative
    /// `deltaY` shows what is further down. The innermost view that can still move takes it.
    ///
    /// - Returns: Whether anything moved.
    @discardableResult
    @_spi(Host) public func send(scrollAt point: LayoutPoint, deltaX: Double, deltaY: Double) -> Bool {
        send(scrollAt: point, deltaX: deltaX, deltaY: deltaY, phase: .discrete)
    }

    @_spi(Host) public func send(scrollAt point: LayoutPoint, deltaX: Double, deltaY: Double, phase: _ScrollWheelPhase, time: Double? = nil) -> Bool {
        var deltaX = deltaX, deltaY = deltaY
        if phase.isMoving, time != nil {
            // The fingers scroll one way at a time, the one they move more along.
            if abs(deltaY) >= abs(deltaX) { deltaX = 0 } else { deltaY = 0 }
        }
        let given = phase, phase = given == .lines ? .discrete : given
        let regions = hitRegions()
        if let time, phase != .discrete, let held = regions.last(where: { $0.region.kind == .scroll && $0.region.holdsWheel() }) {
            Update.begin()
            defer { Update.end() }
            _ = held.region.overscroll?(deltaX, deltaY, phase, time)
            return true
        }
        for hit in regions.reversed() where hit.region.kind == .scroll && hit.visible(point) {
            Update.begin()
            if phase == .ended || phase == .discrete, let time { hit.region.followWheel(0, 0, phase, time) }
            let moved = hit.region.wheel?(deltaX, deltaY, given) ?? hit.region.scroll(deltaX, deltaY)
            if moved, let time { hit.region.followWheel(deltaX, deltaY, phase, time) }
            Update.end()
            if moved { return true }
        }
        guard let time, phase != .discrete else { return false }
        // Nothing has more to show. The outermost one that scrolls that way goes past its end, if it does.
        for hit in regions where hit.region.kind == .scroll && hit.visible(point) {
            Update.begin()
            let taken = hit.region.overscroll?(deltaX, deltaY, phase, time)
            Update.end()
            if let taken { return taken }
        }
        return false
    }

    /// Delivers what was typed to the region that has the keyboard.
    ///
    /// - Returns: Whether there was such a region.
    @discardableResult
    @_spi(Host) public func send(_ input: TextInputEvent) -> Bool {
        let regions = hitRegions()
        switch input {
        case .focusNext, .focusPrevious:
            let fields = regions.map(\.region).filter(\.takesKeyboard)
            guard !fields.isEmpty else { return false }
            let step = input == .focusNext ? 1 : -1
            let current = fields.firstIndex { $0.id == pointerState.focused?.id }
            let next = current.map { ($0 + step + fields.count) % fields.count }
                ?? (step > 0 ? 0 : fields.count - 1)
            setFocus(fields[next], among: regions)
            return true
        default:
            if input == .submit, perform(_KeyShortcut.accept) { return true }
            guard let target = regions.last(where: { $0.region.id == pointerState.focused?.id && $0.region.takesKeyboard })
            else { return false }
            Update.begin()
            target.region.input(input)
            Update.end()
            return true
        }
    }

    /// Presses the button that has `shortcut`, or cancels what is presented when it is Escape. A text input with
    /// the keyboard keeps the keys it types with, and Return when it does something with it.
    ///
    /// - Returns: Whether the keys were taken.
    @discardableResult
    @_spi(Host) public func perform(_ shortcut: _KeyShortcut) -> Bool {
        let regions = hitRegions().map(\.region)
        if let focused = regions.last(where: { $0.id == pointerState.focused?.id && $0.kind == .textInput }) {
            if shortcut == .accept {
                if focused.takesReturn { return false }
            } else if !focused.isReadOnly && shortcut != .cancel && shortcut.modifiers.subtracting(.shift).isEmpty {
                return false
            }
        }
        var action = regions.first { $0.kind == .press && $0.shortcut == shortcut }?.action
        if action == nil, shortcut == .cancel, let barrier = regions.first(where: { $0.kind == .barrier }) {
            action = regions.first { $0.kind == .press && $0.isCancel }?.action ?? barrier.cancel
        }
        guard let action else { return false }
        Update.begin()
        action()
        Update.end()
        return true
    }

    /// Whether a text input or a focusable view has the keyboard.
    @_spi(Host) public var hasFocusedView: Bool { pointerState.focused != nil }

    /// Whether a text input has the keyboard.
    @_spi(Host) public var hasKeyboardFocus: Bool { pointerState.focused?.kind == .textInput }

    @_spi(Host) public var canEditFocusedText: Bool {
        hasKeyboardFocus && pointerState.focused?.isReadOnly == false
    }

    /// Lets the views around the one with the keyboard hear `key`, from the innermost out, until one takes it.
    ///
    /// - Returns: Whether one took it.
    @discardableResult
    @_spi(Host) public func send(key: _KeyInput) -> Bool {
        let regions = hitRegions()
        guard let focused = pointerState.focused,
              let index = regions.lastIndex(where: { $0.region.id == focused.id && $0.region.takesKeyboard })
        else { return false }
        for scope in openScopes(before: index, in: regions).reversed() where scope.kind == .keyInput {
            Update.begin()
            let taken = scope.keyInput(key)
            Update.end()
            if taken { return true }
        }
        return false
    }

    /// Offers a drag from another app to the drop targets.
    ///
    /// - Returns: Whether a target accepts it, or for a drop, took it.
    @discardableResult
    @_spi(Host) public func send(drag event: _DragEvent) -> Bool {
        let regions = hitRegions()
        switch event {
        case let .moved(payload, point):
            return dragOver(payload, at: point, in: regions)
        case .exited:
            return leaveDropTarget(in: regions) && false
        case let .dropped(payload, point):
            return drop(payload, at: point, in: regions)
        }
    }

    /// Whether some view takes what is dropped on it.
    @_spi(Host) public var hasDropTargets: Bool { hitRegions().contains { $0.region.kind == .dropTarget } }

    /// The type identifiers that the drop targets take from other apps, each once.
    @_spi(Host) public func acceptedDropTypes() -> [String] {
        var seen = Set<String>()
        return hitRegions().flatMap { $0.region.dropTarget?.types ?? [] }.filter { seen.insert($0).inserted }
    }

    /// What a drag that begins in `source` carries, with the view of each part if it is on the screen. None is empty.
    private func carried(from source: HitRegion, in regions: [PlacedRegion]) -> [Carried] {
        guard let row = source.dragRow else {
            let placed = regions.last { $0.region.id == source.id && $0.region.kind == .dragSource }
            return source.dragPayload().flatMap { $0.items.isEmpty ? nil : [Carried(payload: $0, view: placed, preview: source.dragPreview)] } ?? []
        }
        var rows: [AnyHashable: PlacedRegion] = [:]
        for region in regions {
            if let row = region.region.dragRow { rows[row.id] = region }
        }
        return row.companions().compactMap { companion in
            var items = companion.items
            let placed = rows[companion.id]
            var preview: () -> (view: AnyView, environment: EnvironmentValues)? = { nil }
            if let placed {
                for part in regions where part.region.kind == .dragPart && part.index > placed.index && part.index < placed.end ?? 0 {
                    items += part.region.dragPayload()?.items ?? []
                    let outer = preview
                    preview = { outer() ?? part.region.dragPreview() }
                }
            } else {
                items += companion.unseen()
            }
            return items.isEmpty ? nil : Carried(payload: _DragPayload(items: items), view: placed, preview: preview)
        }
    }

    private struct Carried {
        let payload: _DragPayload
        let view: PlacedRegion?
        let preview: () -> (view: AnyView, environment: EnvironmentValues)?
    }

    /// The drag of `carried` that begins in the view of `source`.
    private func session(carrying carried: [Carried], from source: PlacedRegion) -> _DragSession {
        let list = readRootOutput(for: DisplayListOutputKey.self)?.items ?? []
        return _DragSession(parts: carried.map { part in
            let place = part.view ?? source
            let bounds = LayoutRect(origin: place.item.frame, size: place.item.size)
            let toDrawing = place.space.fromDrawing.inverted()
            let corners = [(bounds.minX, bounds.minY), (bounds.maxX, bounds.minY), (bounds.minX, bounds.maxY), (bounds.maxX, bounds.maxY)]
                .map { toDrawing.projected(LayoutPoint(x: $0.0, y: $0.1)) }
            let x = corners.map(\.x), y = corners.map(\.y)
            let first = place.index + 1, end = part.view == nil ? first : place.end ?? first
            return _DragPart(
                payload: part.payload, frame: LayoutRect(x: x.min()!, y: y.min()!, width: x.max()! - x.min()!, height: y.max()! - y.min()!),
                items: end <= list.count && first < end ? Array(list[first..<end]) : [], bounds: bounds, preview: part.preview())
        }, isOfRows: source.region.dragRow != nil)
    }

    /// Finds the front drop target under `point` that accepts `payload`, tells the one it leaves and the one it
    /// enters, and tells it where the drag is.
    ///
    /// - Returns: Whether there is one.
    private func dragOver(_ payload: _DragPayload, at point: LayoutPoint, in regions: [PlacedRegion]) -> Bool {
        let target = regions.last {
            $0.region.kind == .dropTarget && $0.visible(point) && ($0.region.dropTarget?.accepts(payload) ?? false)
        }
        if target?.region.id != pointerState.dropOver?.id {
            _ = leaveDropTarget(in: regions)
            if let target {
                pointerState.dropOver = target.region
                Update.begin()
                target.region.dropTarget?.targeted(true)
                Update.end()
            }
        }
        guard let target else { return false }
        pointerState.dropOver = target.region
        Update.begin()
        target.region.dropTarget?.moved(target.relative(point))
        Update.end()
        return true
    }

    /// Drops `payload` on the target under `point` that accepts it, and leaves it.
    ///
    /// - Returns: Whether the target took it.
    private func drop(_ payload: _DragPayload, at point: LayoutPoint, in regions: [PlacedRegion]) -> Bool {
        guard dragOver(payload, at: point, in: regions),
              let target = regions.last(where: { $0.region.id == pointerState.dropOver?.id && $0.region.kind == .dropTarget })
        else { return false }
        Update.begin()
        let taken = target.region.dropTarget?.perform(payload, target.relative(point)) ?? false
        Update.end()
        _ = leaveDropTarget(in: regions)
        return taken
    }

    /// Tells the drop target under the drag, if any, that the drag left it.
    ///
    /// - Returns: Whether there was one.
    private func leaveDropTarget(in regions: [PlacedRegion]) -> Bool {
        guard let over = pointerState.dropOver else { return false }
        pointerState.dropOver = nil
        // It may have been drawn again since; what was last seen of it still has to hear.
        let current = regions.last { $0.region.id == over.id && $0.region.kind == .dropTarget }?.region ?? over
        Update.begin()
        current.dropTarget?.targeted(false)
        Update.end()
        return true
    }

    /// The texts to show while the pointer rests on views, with where those views are drawn, back to front.
    @_spi(Host) public func helpTags() -> [(rect: LayoutRect, text: String)] {
        hitRegions().compactMap { placed in
            guard placed.region.kind == .help, let text = placed.region.tag as? String else { return nil }
            return (LayoutRect(origin: placed.item.frame, size: placed.item.size), text)
        }
    }

    /// The regions with views inside that are still open at `index`, outermost first.
    private func openScopes(before index: Int, in regions: [PlacedRegion]) -> [HitRegion] {
        var open: [HitRegion] = []
        for placed in regions[..<index] {
            switch placed.region.kind {
            case .focusable, .keyInput, .windowActivation:
                open.append(placed.region)
            case .scopeEnd:
                if let last = open.lastIndex(where: { $0.id == placed.region.id }) { open.remove(at: last) }
            default:
                break
            }
        }
        return open
    }

    /// Whether what is at `point` answers to the click that brings its window to the front.
    @_spi(Host) public func allowsWindowActivation(at point: LayoutPoint) -> Bool {
        let regions = hitRegions()
        let reach = reach(at: point)
        guard let index = regions.lastIndex(where: { $0.takesPresses && reach.reaches($0) }) else { return false }
        for scope in openScopes(before: index, in: regions).reversed() {
            if case .windowActivation(let allows) = scope.kind { return allows }
        }
        // Controls do, and what can be dragged, unlike the gestures of an app and the rows of a list.
        let region = regions[index].region
        if let source = regions.last(where: { $0.region.kind == .dragSource && reach.reaches($0) })?.region {
            if source.dragRow == nil || !region.isControl && !carried(from: source, in: regions).isEmpty { return true }
        }
        return region.isControl || region.kind == .option || region.kind == .textInput && !region.takesReturn
    }

    /// What takes the keyboard when `hit` is pressed: a text input itself, or else the innermost focusable view
    /// around it, or nothing.
    private func focusTarget(pressing hit: PlacedRegion?, in regions: [PlacedRegion]) -> HitRegion? {
        guard let hit else { return nil }
        if hit.region.kind == .textInput || hit.region.kind == .focusable { return hit.region }
        guard let index = regions.lastIndex(where: { $0.region === hit.region }) else { return nil }
        return openScopes(before: index, in: regions).last { $0.kind == .focusable }
    }

    /// The characters selected in the input that has the keyboard, to copy them.
    @_spi(Host) public func selectedText() -> String? {
        hitRegions().last { $0.region.id == pointerState.focused?.id && $0.region.kind == .textInput }?.region.selection()
    }

    /// Moves the keyboard as the state tied to the text inputs asks, and takes it from an input that is gone. Call it
    /// after rendering.
    ///
    /// - Returns: Whether the focus moved, so that it has to be rendered again.
    @discardableResult
    @_spi(Host) public func reconcileFocus() -> Bool {
        let regions = hitRegions()
        let fields = regions.map(\.region).filter(\.takesKeyboard)
        var target = pointerState.focused.flatMap { focused in
            // One that scrolled away in a lazy stack, or is temporarily covered by a modal barrier (e.g. an alert),
            // keeps its focus state matching SwiftUI macOS 15.8.3 [O: AtomicUI/Probes, `restaurant-forms`].
            fields.last { $0.id == focused.id }
                ?? (regions.contains { $0.region.hidesKeyboardOwner?(focused.id) == true } ? focused : nil)
                ?? (isKeyboardOwnerBehindBarrier(focused.id) ? focused : nil)
        }
        // The states that were given a value no input here has. They go back to telling which one has the keyboard.
        var strays: [ObjectIdentifier: SharedFocusRequest] = [:]
        if target == nil || fields.contains(where: { $0.id == target?.id }) {
            for field in fields { if let shared = field.sharedFocus, shared.hasValue { strays[shared.state.id] = shared } }
            for field in fields where field.wantsFocus == true { field.sharedFocus.map { strays[$0.state.id] = nil } }
        }
        var requested: [UInt64: Bool] = [:]
        for field in fields {
            if let id = field.sharedFocus?.state.id, strays[id] != nil {
                requested[field.id] = field.id == target?.id
                continue
            }
            guard let wants = field.wantsFocus else { continue }
            requested[field.id] = wants
            guard wants != pointerState.requested[field.id] else { continue }
            if wants {
                target = field
            } else if pointerState.requested[field.id] == true, target?.id == field.id {
                target = nil
            }
        }
        if let focused = pointerState.focused, target?.id == focused.id,
           !fields.contains(where: { $0.id == focused.id }),
           let previous = pointerState.requested[focused.id] {
            requested[focused.id] = previous
        }
        pointerState.requested = requested
        let moved = setFocus(target, among: regions)
        // One written again since it was drawn will be asked again.
        let left = strays.values.filter { $0.state.version() == $0.version }
        guard !left.isEmpty else { return moved }
        Update.begin()
        for stray in left {
            if let target, let shared = target.sharedFocus, shared.state.id == stray.state.id { shared.point() } else { stray.state.clear() }
        }
        Update.end()
        return true
    }

    /// The region that has the keyboard, by its identity.
    @_spi(Host) public var keyboardRegion: UInt64? { pointerState.focused?.id }

    /// Gives the keyboard to the region with this identity, or takes it from it, as assistive technologies ask.
    @discardableResult
    @_spi(Host) public func setKeyboard(_ isGiven: Bool, region id: UInt64) -> Bool {
        let regions = hitRegions()
        guard isGiven else { return keyboardRegion == id ? setFocus(nil, among: regions) : false }
        guard let target = regions.last(where: { $0.region.id == id && $0.region.takesKeyboard })?.region else { return false }
        return setFocus(target, among: regions)
    }

    /// Gives the keyboard to `target` and tells both inputs. When the keyboard reaches the input without
    /// the pointer, as Tab or a focus state bring it, the input selects what it holds.
    ///
    /// - Returns: Whether the focus moved.
    @discardableResult
    private func setFocus(_ target: HitRegion?, among regions: [PlacedRegion], fromPointer: Bool = false) -> Bool {
        guard target?.id != pointerState.focused?.id else { return false }
        // The one that had it may be gone or disabled; what was last seen of it still has to hear.
        let previous = regions.last { $0.region.id == pointerState.focused?.id && $0.region.takesKeyboard }?.region
            ?? pointerState.focused
        pointerState.focused = target
        Update.begin()
        previous?.focus(false)
        target?.focus(true)
        let around = target.flatMap { target in
            regions.lastIndex { $0.region.id == target.id && $0.region.takesKeyboard }
        }.map { openScopes(before: $0, in: regions).filter { $0.focusWithin != nil } } ?? []
        for scope in pointerState.focusScopes where !around.contains(where: { $0.id == scope.id }) { scope.focusWithin?(false) }
        for scope in around where !pointerState.focusScopes.contains(where: { $0.id == scope.id }) { scope.focusWithin?(true) }
        pointerState.focusScopes = around
        if !fromPointer { target?.selectsAll?() }
        Update.end()
        return true
    }

    /// The regions of the drawing, back to front, each with what clips and effects do to it.
    private func hitRegions() -> [PlacedRegion] {
        let items = readRootOutput(for: DisplayListOutputKey.self)?.items ?? []
        // Each pass asks several times. The same storage, which `placedRegions` keeps alive, holds the same drawing.
        if let placedRegions, placedRegions.items.hasSameStorage(as: items) { return placedRegions.regions }
        let regions = placeRegions(of: items)
        placedRegions = (items, regions)
        return regions
    }

    /// Whether `id` is still a live keyboard-taking region (or hidden by a lazy stack) behind a modal `.barrier`.
    private func isKeyboardOwnerBehindBarrier(_ id: UInt64) -> Bool {
        let items = readRootOutput(for: DisplayListOutputKey.self)?.items ?? []
        var found = false
        var sawBarrier = false
        walk(items) { _, item, space in
            guard item.contentKind == .hitRegion, case .hitRegion(let region)? = item.content else { return }
            if region.kind == .barrier, item.allowsHitTesting {
                sawBarrier = true
                return
            }
            guard !space.isHidden else { return }
            if (region.id == id && region.takesKeyboard) || region.hidesKeyboardOwner?(id) == true {
                found = true
            }
        }
        return sawBarrier && found
    }

    private func placeRegions(of items: [DisplayListItem]) -> [PlacedRegion] {
        var regions: [PlacedRegion] = []
        // The places of those whose end has not come.
        var open: [Int] = []
        walk(items) { index, item, space in
            // What cannot be seen at all cannot be pressed.
            guard item.contentKind == .hitRegion, case .hitRegion(let region)? = item.content,
                  !space.isHidden || region.kind == .barrier else { return }
            switch region.kind {
            case .contentShape, .disabled:
                return
            case .scopeEnd:
                guard let last = open.lastIndex(where: { regions[$0].region.id == region.id }) else { return }
                let start = open.remove(at: last)
                regions[start].end = index
                guard regions[start].region.isScope else { return }
            case .barrier where item.allowsHitTesting:
                regions.removeAll()
                open.removeAll()
                guard !space.isHidden else { return }
            default:
                break
            }
            if region.isClosed { open.append(regions.count) }
            regions.append(PlacedRegion(item: item, region: region, space: space, index: index))
        }
        return regions
    }

    private func reach(at point: LayoutPoint, isHovering: Bool = false) -> PointerReach {
        PointerReach(at: point, in: readRootOutput(for: DisplayListOutputKey.self)?.items ?? [], isHovering: isHovering)
    }

    /// The regions that a press at `point` goes to, back to front. What a barrier covers hears nothing, and neither does what
    /// is behind something else, whether that does anything with the press or not.
    private func pressed(at point: LayoutPoint, in regions: [PlacedRegion]) -> [PlacedRegion] {
        let under = regions.filter { $0.takesPresses && $0.visible(point) }
        guard !under.isEmpty else { return [] }
        let reached = under.filter(reach(at: point).reaches)
        return reached.lastIndex { $0.region.kind == .barrier }.map { Array(reached[$0...]) } ?? reached
    }

    /// The platform's view that the pointer finds at `point`: the one in front there, unless something after it takes the
    /// pointer.
    @_spi(Host) public func platformView(at point: LayoutPoint) -> PlatformViewHandle? {
        var found: PlatformViewHandle?
        let reach = reach(at: point)
        walk(readRootOutput(for: DisplayListOutputKey.self)?.items ?? []) { index, item, space in
            guard !space.isHidden else { return }
            switch item.contentKind {
            case .platformView:
                if case .platformView(let handle)? = item.content, reach.isInFront(index) { found = handle }
            case .hitRegion:
                if found != nil, case .hitRegion(let region)? = item.content, region.takesPresses,
                   reach.reaches(PlacedRegion(item: item, region: region, space: space, index: index)) { found = nil }
            default: break
            }
        }
        return found
    }
}

/// Goes over the items back to front with what the effects around each one do to it.
func walk(
    _ items: [DisplayListItem],
    onSpacePush: (() -> Void)? = nil,
    _ visit: (_ index: Int, _ item: borrowing DisplayListItem, _ space: borrowing PointerSpace) -> Void
) {
    var open = [PointerSpace()]
    // Count of nested effects that do not alter PointerSpace on top of each entry in `open`.
    var unchangedDepth = [0]
    for index in items.indices {
        switch items[index].contentKind {
        case .beginClip:
            if case .beginClip(let radius, _, let elements, let isEOFilled, _)? = items[index].content {
                var space = open[open.count - 1]
                space.clips.append(PointerSpace.Clip(
                    rect: LayoutRect(origin: items[index].frame, size: items[index].size),
                    fromDrawing: space.fromDrawing, cornerRadius: radius,
                    elements: elements, isEOFilled: isEOFilled, cutsPointer: items[index].allowsHitTesting))
                open.append(space)
                unchangedDepth.append(0)
                onSpacePush?()
            }
        case .beginOpacity:
            if case .beginOpacity(let opacity)? = items[index].content {
                if opacity < 1 {
                    var space = open[open.count - 1]
                    space.isHidden = space.isHidden || opacity <= 0
                    space.fades.append(PointerSpace.Fade(index: index, opacity: opacity))
                    open.append(space)
                    unchangedDepth.append(0)
                    onSpacePush?()
                } else {
                    unchangedDepth[unchangedDepth.count - 1] += 1
                }
            }
        case .beginTransform:
            if case .beginTransform(let transform)? = items[index].content {
                var space = open[open.count - 1]
                let matrix = transform.matrix(origin: items[index].frame, size: items[index].size)
                space.fromDrawing = space.fromDrawing.concatenating(matrix.inverted())
                open.append(space)
                unchangedDepth.append(0)
                onSpacePush?()
            }
        case .beginNonSpatialEffect:
            unchangedDepth[unchangedDepth.count - 1] += 1
        case .endEffect:
            let top = unchangedDepth.count - 1
            if unchangedDepth[top] > 0 {
                unchangedDepth[top] -= 1
            } else if open.count > 1 {
                open.removeLast()
                unchangedDepth.removeLast()
            }
        default:
            visit(index, items[index], open[open.count - 1])
        }
    }
}

/// Where the pointer is for what is inside some effects.
struct PointerSpace {
    /// Takes a point of the drawing to the coordinates in which the content was laid out.
    var fromDrawing = ProjectionTransform()
    /// What clips let through, each in the coordinates it was laid out in.
    var clips: [Clip] = []
    var isHidden = false
    /// The opacities around it.
    var fades: [Fade] = []
    var opacity: Double { fades.reduce(1) { $0 * $1.opacity } }

    struct Fade {
        /// Where it begins in the list.
        var index: Int
        var opacity: Double
    }

    struct Clip {
        var rect: LayoutRect
        var fromDrawing: ProjectionTransform
        var cornerRadius: Double
        /// The outline of a shape that is not a rectangle, from the corner of `rect`.
        var elements: [Path.Segment]?
        var isEOFilled: Bool
        /// Whether what it cuts out is not there for the pointer either.
        var cutsPointer: Bool

        /// Whether it leaves what is at `point` of the drawing.
        func contains(_ point: LayoutPoint) -> Bool {
            let point = fromDrawing.projected(point)
            guard let elements else { return rect.holds(point) }
            return Path(elements).graphicsPath.contains(AtomicGraphics.CGPoint(x: point.x - rect.minX, y: point.y - rect.minY),
                                                        evenOdd: isEOFilled)
        }
    }

    /// Whether what the clips leave has `point`, for the pointer.
    func letsThrough(_ point: LayoutPoint) -> Bool {
        clips.allSatisfy { !$0.cutsPointer || $0.contains(point) }
    }
}

extension LayoutRect {
    /// Whether the point is inside, or at its start but not at its end, so that of two that touch only one has it.
    func holds(_ point: LayoutPoint) -> Bool {
        point.x >= minX && point.x < maxX && point.y >= minY && point.y < maxY
    }
}

/// A hit region where it is drawn.
struct PlacedRegion {
    let item: DisplayListItem
    let region: HitRegion
    let space: PointerSpace
    /// Where it is in the list, and where what is inside of it ends.
    let index: Int
    var end: Int?

    /// `point` of the drawing, in the coordinates in which the region was laid out.
    func local(_ point: LayoutPoint) -> LayoutPoint {
        space.fromDrawing.projected(point)
    }

    /// Where `point` is from the corner of the region.
    func relative(_ point: LayoutPoint) -> LayoutPoint {
        let local = local(point)
        return LayoutPoint(x: local.x - item.frame.x, y: local.y - item.frame.y)
    }

    func contains(_ point: LayoutPoint) -> Bool {
        let relative = relative(point)
        return item.allowsHitTesting
            && relative.x >= 0 && relative.x < item.size.width && relative.y >= 0 && relative.y < item.size.height
            && item.contentHitShapes.allSatisfy { $0.contains(relative, for: region.kind) }
    }

    func gestureLocation(_ point: LayoutPoint, in coordinateSpace: CoordinateSpace) -> LayoutPoint {
        switch coordinateSpace {
        case .global:
            let root = item.gestureCoordinateSpaces?.root ?? .zero
            return LayoutPoint(x: point.x + root.x, y: point.y + root.y)
        case .local: return relative(point)
        case let .named(name):
            guard let frame = item.gestureCoordinateSpaces?.frames[name] else { return relative(point) }
            let position = local(point)
            return LayoutPoint(x: position.x - frame.origin.x, y: position.y - frame.origin.y)
        }
    }

    var takesPresses: Bool { region.takesPresses }

    /// Whether `point` is on a part of the region that a scroll view, or another container, does not leave out.
    func visible(_ point: LayoutPoint) -> Bool { contains(point) && space.letsThrough(point) }
}

extension HitRegion {
    /// Whether it can have the keyboard: a text input or a focusable view.
    var takesKeyboard: Bool { kind == .textInput || kind == .focusable }
}
