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
    private var drawn: LayoutPoint?
    private var limit = LayoutPoint.zero
    private var target: LayoutPoint?
    private var motion: Motion?

    /// The marked view at the anchor of the scroll view, as last told.
    var shownID: AnyHashable?
    var phase = ScrollPhase.idle
    /// Whether the phase it begins with was told.
    var hasToldPhase = false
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
    }

    /// Hears where the rows of `span` go, `spacing` apart.
    func place(_ span: LazyRowSpan, in region: LayoutRect, vertical: Bool, spacing: Double, drawing: LazyDrawing) {
        hasLazyRows = true
        let count = span.positions.count
        let start = vertical ? region.minY : region.minX
        let step = ((vertical ? region.height : region.width) + spacing) / Double(count)
        let content = vertical ? origin.y : origin.x
        for anchor in anchors where anchor.rows === span.rows && anchor.generation == span.rows.generation
            && span.positions.contains(anchor.position) {
            found[ObjectIdentifier(span.rows)] = start - content + Double(anchor.position - span.positions.lowerBound) * step
        }
        let top = vertical ? visible.minY : visible.minX
        if start <= top, top < start + step * Double(count) {
            let offset = min(count - 1, Int((top - start) / step))
            nextAnchors.append(Anchor(
                rows: span.rows, generation: span.rows.generation, position: span.positions.lowerBound + offset,
                place: start - content + Double(offset) * step, isVertical: vertical))
        }

        guard !span.isMade else { return }
        guard let shown = drawing.visible, step > 0 else { return want(span, 0..<count) }
        guard !drawing.hides(region) else { return }
        guard step.isFinite else { return }
        let first = (vertical ? shown.minY : shown.minX) - start, last = (vertical ? shown.maxY : shown.maxX) - start
        func offsets(_ margin: Double) -> Range<Int> {
            let from = min(count, max(0, Int(((first - margin) / step).rounded(.down))))
            return from..<max(from, min(count, Int(((last + margin) / step).rounded(.up))))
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
        guard rowsWereMade, let drawn else { return nil }
        // The end stays the end.
        if self.limit.y > 0, drawn.y >= self.limit.y { return moved(y: limit.y - drawn.y) }
        if self.limit.x > 0, drawn.x >= self.limit.x { return moved(x: limit.x - drawn.x) }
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

    /// Ends the drawing, and has the rows it lacks made.
    func end(at drawn: LayoutPoint, limit: LayoutPoint) {
        self.drawn = drawn
        self.limit = limit
        anchors = nextAnchors
        rowsWereMade = false
        guard !wanted.isEmpty, let host else { return }
        let wanted = wanted
        host.enqueueViewportUpdate { [weak self] _ in
            for request in wanted where request.generation == request.rows.generation {
                request.rows.make(request.positions)
            }
            self?.rowsWereMade = true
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
            host.stopMoving(self)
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

    /// Asks for the next step, and returns whether the scroll view is still there.
    func step() -> Bool {
        guard let tick = frameTick.attribute else { return false }
        tick.value &+= 1
        return true
    }
}
