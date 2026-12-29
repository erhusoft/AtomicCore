import AtomicGraph

/// What a scroll view remembers between one drawing and the next for the lazy stacks inside it: which rows they have
/// to make, what has to stay in place while they are made, and where a scroll with an animation is.
final class LazyScroll {
    /// A row at the beginning of what is shown.
    private struct Anchor {
        let rows: LazyRows
        let generation: Int
        let position: Int
        /// Where it begins in the content.
        let place: Double
        let isVertical: Bool
        let isMade: Bool
    }

    private struct Motion {
        var from: LayoutPoint
        var to: LayoutPoint
        let animation: Animation
        let start: Double
    }

    private weak var host: GraphHost?
    private let frameTick: WeakAttribute<UInt64>
    private var hasLazyRows = false

    // MARK: Between drawings
    private var anchors: [Anchor] = []
    private var rowsWereMade = false
    private var estimateUpdated = false
    private var drawn: LayoutPoint?
    private var limit = LayoutPoint.zero
    private var target: LayoutPoint?
    private var motion: Motion?

    /// The marked view at the anchor of the scroll view, as last told.
    var shownID: AnyHashable?
    var phase = ScrollPhase.idle
    /// Whether the phase it begins with was told.
    var hasToldPhase = false
    /// Hover / drag state for the vertical and horizontal scrollbars.
    var hoveredVerticalBar = false
    var hoveredHorizontalBar = false
    var draggedVerticalBar = false
    var draggedHorizontalBar = false
    /// Where inside the scrollbar thumb the current drag began, so the thumb tracks the pointer without jumping.
    var verticalBarGrabOffset: Double?
    var horizontalBarGrabOffset: Double?
    /// Requests a redraw when scrollbar hover/drag state changes.
    func invalidateBar() {
        guard let tick = frameTick.attribute else { return }
        tick.value &+= 1
    }
    /// Notes that a lazy container's accumulated row-size estimate changed and triggered a layout pass.
    func noteEstimateChanged() { estimateUpdated = true }

    /// Whether what is shown is not what was at first.
    var hasBeenScrolled: Bool { drawn.map { $0.x > 0.5 || $0.y > 0.5 } ?? false }

    /// Where the content goes so that its anchor is where it was, at first or after a change of size; `nil` when it
    /// does not have to move.
    func anchored(_ position: LayoutPoint, limit: LayoutPoint, initial: UnitPoint?, sizeChanges: UnitPoint?) -> LayoutPoint? {
        guard let drawn else {
            guard let initial, limit != .zero else { return nil }
            return LayoutPoint(x: limit.x * initial.x, y: limit.y * initial.y)
        }
        guard let sizeChanges, self.limit != limit else { return nil }
        // Only what was at the anchor stays at it.
        func isThere(_ value: Double, _ length: Double, _ anchor: Double) -> Bool { abs(value - length * anchor) < 1 }
        guard isThere(drawn.x, self.limit.x, sizeChanges.x), isThere(drawn.y, self.limit.y, sizeChanges.y) else { return nil }
        return LayoutPoint(x: limit.x * sizeChanges.x, y: limit.y * sizeChanges.y)
    }

    // MARK: While drawing
    private var visible = LayoutRect.zero
    private var origin = LayoutPoint.zero
    private var nextAnchors: [Anchor] = []
    private var found: [ObjectIdentifier: Double] = [:]
    private var wanted: [(rows: LazyRows, generation: Int, positions: Range<Int>)] = []
    /// The rows that are made and far from what is shown.
    private var far: [(rows: LazyRows, generation: Int, row: LazyRows.Released)] = []
    /// Rows are released this many at a time.
    private static let releasedAtOnce = 32

    init(host: GraphHost?, frameTick: Attribute<UInt64>) {
        self.host = host
        self.frameTick = WeakAttribute(frameTick)
    }

    /// Begins a drawing of the content at `origin`, seen through `visible`.
    func begin(at origin: LayoutPoint, visible: LayoutRect) {
        self.origin = origin
        self.visible = visible
        nextAnchors = []
        found = [:]
        wanted = []
        far = []
    }

    /// Hears where the rows of `span` go, `spacing` before what is next, with `breadth` on offer across the line.
    func place(
        _ span: LazyRowSpan, in region: LayoutRect, breadth: Double, vertical: Bool, spacing: Double, drawing: LazyDrawing
    ) {
        hasLazyRows = true
        let count = span.positions.count
        let start = vertical ? region.minY : region.minX
        // One row, or all those of a line that has them together.
        let places = count > 1 ? span.unmade?.places(for: breadth) ?? RowPlaces()
            : RowPlaces(count: 1, length: vertical ? region.height : region.width, gap: spacing)
        let content = vertical ? origin.y : origin.x
        for anchor in anchors where anchor.rows === span.rows && anchor.generation == span.rows.generation
            && span.positions.contains(anchor.position) {
            found[ObjectIdentifier(span.rows)] = start - content + places.start(of: anchor.position - span.positions.lowerBound)
        }
        let top = vertical ? visible.minY : visible.minX
        let bottom = vertical ? visible.maxY : visible.maxX
        let existingAnchorIndex = nextAnchors.firstIndex { $0.rows === span.rows }
        if span.isMade, start < bottom, start + places.end > top {
            // Prefer the first materialized visible row as the scroll anchor so newly materialized rows growing upward
            // above it do not falsely shift the viewport.
            if existingAnchorIndex == nil || !nextAnchors[existingAnchorIndex!].isMade {
                let anchor = Anchor(
                    rows: span.rows, generation: span.rows.generation, position: span.positions.lowerBound,
                    place: start - content, isVertical: vertical, isMade: true)
                if let idx = existingAnchorIndex { nextAnchors[idx] = anchor } else { nextAnchors.append(anchor) }
            }
        } else if existingAnchorIndex == nil, start <= top, top < start + places.end {
            let offset = min(count - 1, Int(places.position(at: top - start)))
            nextAnchors.append(Anchor(
                rows: span.rows, generation: span.rows.generation, position: span.positions.lowerBound + offset,
                place: start - content + places.start(of: offset), isVertical: vertical, isMade: false))
        }

        guard !span.isMade else {
            guard let shown = drawing.visible else { return }
            let position = span.positions.lowerBound
            let near = max(400, vertical ? shown.height : shown.width)
            let end = vertical ? region.maxY : region.maxX
            if end < (vertical ? shown.minY : shown.minX) - near || start > (vertical ? shown.maxY : shown.maxX) + near {
                guard span.rows.mayRelease(position) else { return }
                far.append((span.rows, span.rows.generation, .init(position: position, breadth: breadth, gap: spacing)))
            } else {
                span.rows.isNear(position)
            }
            return
        }
        guard let shown = drawing.visible, places.end > 0 else { return want(span, 0..<count) }
        guard !drawing.hides(region) else { return }
        guard places.end.isFinite else { return }
        let first = (vertical ? shown.minY : shown.minX) - start, last = (vertical ? shown.maxY : shown.maxX) - start
        func offsets(_ margin: Double) -> Range<Int> {
            let from = min(count, Int(places.position(at: first - margin).rounded(.down)))
            return from..<max(from, min(count, Int(places.position(at: last + margin).rounded(.up))))
        }
        // Once some are needed a few more are made with them, so that not every step of a scroll has to make rows.
        if !offsets(drawing.margin).isEmpty { want(span, offsets(drawing.margin * 2)) }
    }

    private func want(_ span: LazyRowSpan, _ offsets: Range<Int>) {
        let lower = span.positions.lowerBound
        let positions = (lower + offsets.lowerBound)..<(lower + offsets.upperBound)
        if let last = wanted.last, last.rows === span.rows, last.positions.upperBound == positions.lowerBound {
            wanted[wanted.count - 1].positions = last.positions.lowerBound..<positions.upperBound
        } else {
            wanted.append((span.rows, span.rows.generation, positions))
        }
    }

    /// How far the content has to move for what was shown to stay in its place, when making rows changed how long the
    /// ones before it are.
    func displacement(limit: LayoutPoint) -> LayoutPoint? {
        guard let drawn else { return nil }
        if rowsWereMade || estimateUpdated {
            // The end stays the end.
            if self.limit.y > 0, drawn.y >= self.limit.y { return moved(y: limit.y - drawn.y) }
            if self.limit.x > 0, drawn.x >= self.limit.x { return moved(x: limit.x - drawn.x) }
        }
        guard rowsWereMade else { return nil }
        for anchor in anchors.reversed() {
            guard let place = found[ObjectIdentifier(anchor.rows)] else { continue }
            return anchor.isVertical ? moved(y: place - anchor.place) : moved(x: place - anchor.place)
        }
        return nil
    }

    private func moved(x: Double = 0, y: Double = 0) -> LayoutPoint? {
        abs(x) > 0.01 || abs(y) > 0.01 ? LayoutPoint(x: x, y: y) : nil
    }

    /// Moves what is remembered by `displacement`.
    func displace(_ displacement: LayoutPoint) {
        func move(_ point: inout LayoutPoint) {
            point.x += displacement.x
            point.y += displacement.y
        }
        if target != nil { move(&target!) }
        if motion != nil {
            move(&motion!.from)
            move(&motion!.to)
        }
    }

    /// Ends the drawing, and has the rows it lacks made and those it has too many of released.
    func end(at drawn: LayoutPoint, limit: LayoutPoint) {
        self.drawn = drawn
        self.limit = limit
        anchors = nextAnchors
        rowsWereMade = false
        estimateUpdated = false
        if far.count < Self.releasedAtOnce { far = [] }
        guard !wanted.isEmpty || !far.isEmpty, let host else { return }
        if wanted.contains(where: { $0.rows.needsInitialRows }) {
            // Defer initial onAppear until the first visible lazy rows are materialized [O: AtomicUI/Probes, `lifecycle`].
            for request in wanted { request.rows.needsInitialRows = false }
            host.hasNewReaders = true
        }
        let wanted = wanted, far = Dictionary(grouping: far) { ObjectIdentifier($0.rows) }
        self.far = []
        host.enqueueViewportUpdate { [weak self] host in
            for request in wanted where request.generation == request.rows.generation {
                request.rows.make(request.positions)
            }
            for group in far.values where group[0].generation == group[0].rows.generation {
                group[0].rows.release(group.map(\.row), focused: host.pointerState.focused?.id)
            }
            self?.rowsWereMade = true
        }
    }

    // MARK: - Past the ends

    var bounce = ScrollBounce()
    /// When it is at rest, if nothing else moves it.
    private var restTime: Double?
    /// Whether it is a wheel that moved it.
    var wasWheeled = false
    var willRest: Bool { restTime != nil }
    /// Hears that it is at rest.
    var onRest: () -> Void = {}

    /// How far past its ends the content is now.
    func stretch(displayScale: Double) -> LayoutPoint {
        bounce.stretch(at: host?.animationTime, displayScale: displayScale)
    }

    /// Draws it again, and goes on for as long as it moves by itself.
    func bounceChanged() {
        if bounce.isGoingBack { host?.keepMoving(self) }
        _ = step()
    }

    /// Is at rest at `time`, unless it moves before.
    func rest(at time: Double?) {
        restTime = time
        if time != nil { host?.keepMoving(self) }
    }

    /// Takes a movement of the wheel that nothing could scroll by, or one of a gesture it already holds, from a content
    /// at `position` that ends at `limit`.
    ///
    /// - Parameters:
    ///   - movement: How the offset would move, along the axes it scrolls.
    ///   - scroll: Scrolls by the same movement, if there is more to show.
    ///   - enter: Hears the phases it goes through.
    /// - Returns: Whether it took it, or `nil` when it is not for it to say.
    func overscroll(
        _ movement: LayoutPoint, _ phase: _ScrollWheelPhase, at time: Double, bounceAxes: Axis.Set,
        position: LayoutPoint, limit: LayoutPoint, scroll: () -> Bool, enter: (ScrollPhase) -> Void
    ) -> Bool? {
        switch phase {
        case .discrete, .lines:
            return nil
        case .active, .momentum:
            guard movement != .zero else { return nil }
            let isPast = bounce.isStretched(along: movement)
            // Pulled along one axis, it can still scroll along the other.
            if bounce.holdsWheel, !isPast, phase == .active, scroll() {
                bounce.follow(movement, at: time)
                return true
            }
            guard isPast || bounceAxes.contains(movement.y != 0 ? .vertical : .horizontal) else { return false }
            if phase == .momentum {
                if !bounce.holdsWheel {
                    bounce.follow(movement, at: time)
                    bounce.release(velocity: bounce.velocity(at: time), at: time)
                }
            } else {
                bounce.grab(at: time)
                bounce.follow(movement, at: time)
                bounce.pull(movement)
                enter(.interacting)
            }
            bounceChanged()
            return true
        case .ended:
            guard !bounce.isGoingBack else { return true }
            let velocity = bounce.velocity(at: time)
            /// The speed that takes it past an end where it already is.
            func outward(_ speed: Double, _ place: Double, _ limit: Double, _ axis: Axis.Set) -> Double {
                guard bounceAxes.contains(axis) else { return 0 }
                return place <= 0 && speed < 0 || place >= limit && speed > 0 ? speed : 0
            }
            let isHeld = bounce.holdsWheel
            bounce.release(velocity: LayoutPoint(x: outward(velocity.x, position.x, limit.x, .horizontal),
                                                 y: outward(velocity.y, position.y, limit.y, .vertical)), at: time)
            if velocity != .zero { enter(.decelerating) }
            // Held, but by less than what can be seen.
            if isHeld, !bounce.isGoingBack { enter(.idle) }
            bounceChanged()
            return isHeld || bounce.isGoingBack ? true : nil
        case .momentumEnded:
            let isHeld = bounce.holdsWheel
            bounce.endMomentum()
            return isHeld ? true : nil
        }
    }

    private func settle() {
        guard let now = host?.animationTime else { return }
        if bounce.settle(at: now) {
            host?.stopMoving(self)
            onRest()
        }
        if let restTime, now >= restTime, !bounce.isGoingBack {
            self.restTime = nil
            host?.stopMoving(self)
            onRest()
        }
    }

    // MARK: - Animation

    var isMoving: Bool { motion != nil }

    /// Where the content is on its way to `target`. A scroll past rows that may not be there yet goes there step by step,
    /// so that they are made on the way; a shorter one, or one with no lazy rows, is animated as any other change.
    func position(movingTo target: LayoutPoint) -> LayoutPoint {
        guard let host, let now = host.animationTime else { return target }
        if target != self.target {
            self.target = target
            motion = nil
            if hasLazyRows, let drawn, let animation = host.currentChangeAnimation,
               max(abs(target.x - drawn.x), abs(target.y - drawn.y)) > LazyDrawing.nearby {
                motion = Motion(from: drawn, to: target, animation: animation, start: now)
            }
        }
        guard let motion else {
            if !bounce.isGoingBack, restTime == nil { host.stopMoving(self) }
            return target
        }
        let progress = motion.animation.evaluate(from: 0, to: 1, initialVelocity: 0, time: now - motion.start)
        guard !progress.isFinished else {
            self.motion = nil
            host.stopMoving(self)
            return target
        }
        host.keepMoving(self)
        return LayoutPoint(x: motion.from.x + (motion.to.x - motion.from.x) * progress.value,
                           y: motion.from.y + (motion.to.y - motion.from.y) * progress.value)
    }

    /// Asks for the next step, and returns whether there are more after it: not once it is at rest, or gone.
    func step() -> Bool {
        guard let tick = frameTick.attribute else { return false }
        tick.value &+= 1
        settle()
        return isMoving || bounce.isGoingBack || willRest
    }
}
