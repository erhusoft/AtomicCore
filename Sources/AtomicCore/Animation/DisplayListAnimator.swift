import AtomicGraph
import Foundation

/// Draws the steps between one display list and the next, see docs/DISENO-ANIMACIONES.md.
///
/// Items are matched between lists by their identity, their kind and their order among equals. A matched item that
/// changes with an animation goes there from how it is drawn now; without one it jumps. With an animation, items that
/// arrive fade in and items that leave fade out.
@_spi(Host) public struct DisplayListAnimator {
    private struct Key: Hashable {
        var identity: UInt32
        var payload: Int
        var ordinal: Int
    }

    private struct Motion {
        var fromRect: LayoutRect
        var fromContent: DisplayListContent?
        var fromOpacity: Double
        /// What was drawn before, when it cannot turn into the new content and both are cross-faded.
        var replaced: DisplayListContent?
        /// The shape it was drawn from, when its data is animated.
        var fromShape: AnimatableShapeSource?
        var animation: Animation
        var start: Double
        var initialVelocity: Double = 0
    }

    private struct Tracked {
        var item: DisplayListItem
        var motion: Motion?
    }

    /// Items that left together, still being drawn while they fade out.
    private struct Ghost {
        var items: [DisplayListItem]
        /// The item they followed, or `nil` when they were first.
        var after: Key?
        var opacity: Double
        var animation: Animation
        var start: Double
        /// How they leave, when they have a transition. Without one they fade.
        var plan: TransitionPlan?
        /// The views that left with them and want to hear of it.
        var views: Set<ObjectIdentifier>
        var number: Int
    }

    /// A view with a transition that is on its way in.
    private struct Arrival {
        var plan: TransitionPlan
        var animation: Animation
        var start: Double
        /// How far along it starts, when it was on its way out.
        var from = 0.0
    }

    /// How an item is drawn at some instant.
    private struct Frame {
        var rect: LayoutRect
        var content: DisplayListContent?
        var opacity = 1.0
        var replaced: DisplayListContent?
        var shape: AnimatableShapeSource?
        var isFinished = true
    }

    private var tracked: [Key: Tracked] = [:]
    private var order: [Key] = []
    /// Whether any of the tracked items is on its way somewhere.
    private var hasMotions = false
    /// The last list, when nothing in it moved. `tracked` and `order` are made from it once something does.
    private var settled: [DisplayListItem]?
    private var ghosts: [Ghost] = []
    /// How many times something has left.
    private var departures = 0
    private var transitions: Set<ObjectIdentifier> = []
    private var arrivals: [ObjectIdentifier: Arrival] = [:]
    private var scopeValues: [ObjectIdentifier: AnimationScope] = [:]
    private var hasDrawn = false
    private var matchedSources: [MatchedGeometryKey: (key: Key, frame: LayoutRect, anchor: UnitPoint)] = [:]
    private var lastTime: Double?
    private var trackedVelocities: [Key: (dx: Double, dy: Double)] = [:]
    private var isContinuousTransaction = false
    private var tracksVelocityTransaction = false

    /// Whether something else is still moving, such as a scroll view, so that what waits for the end waits more.
    @_spi(Host) public var waits = false

    @_spi(Host) public init() {}

    /// Whether another frame would draw something different.
    @_spi(Host) public var isAnimating: Bool {
        !ghosts.isEmpty || !arrivals.isEmpty || hasMotions
    }

    /// Whether a view that is no longer in the list is still on its way out.
    @_spi(Host) public func isLeaving(_ view: ObjectIdentifier) -> Bool {
        ghosts.contains { $0.views.contains(view) }
    }

    /// The first and the last of what is on its way out, numbered as it leaves.
    @_spi(Host) public var leaving: ClosedRange<Int>? {
        guard let first = ghosts.first, let last = ghosts.last else { return nil }
        return first.number...last.number
    }

    /// The items to draw at `time` for the list `items`, changed in `transaction`.
    @_spi(Host) public mutating func items(
        for items: [DisplayListItem], transaction: Transaction, at time: Double
    ) -> [DisplayListItem] {
        transactionValues = transaction.values
        isContinuousTransaction = transaction.isContinuous
        tracksVelocityTransaction = transaction.tracksVelocity
        defer {
            transactionValues = TransactionValues()
            isContinuousTransaction = false
            tracksVelocityTransaction = false
            lastTime = time
        }
        completions.formUnion(transaction.completions)
        let drawn = self.items(for: items, animation: transaction.animation, at: time)
        // What waited for the animations runs once its criteria are satisfied:
        // `.logicallyComplete` fires as soon as active motions/arrivals settle;
        // `.removed` waits until departing ghosts have also finished leaving.
        if !waits, !completions.actions.isEmpty {
            let logicallyDone = !hasMotions && arrivals.isEmpty
            let fullyRemoved = !isAnimating
            if logicallyDone || fullyRemoved {
                var ready: [TransactionCompletions.Action] = []
                var remaining: [TransactionCompletions.Action] = []
                for action in completions.actions {
                    let shouldFire = action.criteria == .removed ? fullyRemoved : logicallyDone
                    if shouldFire { ready.append(action) } else { remaining.append(action) }
                }
                if !ready.isEmpty {
                    completions.actions = remaining
                    ready.forEach { $0.run() }
                }
            }
        }
        return drawn
    }

    @_spi(Host) public mutating func items(
        for items: [DisplayListItem], animation: Animation?, at time: Double
    ) -> [DisplayListItem] {
        transactionAnimation = animation
        if settle(items, animation: animation) { return items }
        trackSettled()
        let keys = keys(of: items)
        let scrollOffsets = scrollDeltas(of: items)
        let animations = animations(of: items, transaction: animation)
        removeItems(notIn: Set(keys), following: zip(keys, animations).map { ($0, $1) }, at: time)

        let ranges = transitionRanges(of: items)
        let new = start(ranges, of: items, animations: animations, at: time)
        // Items of a view with a transition come in as it says, not on their own.
        var carried = Set<Int>()
        for (identity, range) in ranges where new.contains(identity) || arrivals[identity] != nil {
            carried.formUnion(range)
        }

        var newTracked: [Key: Tracked] = [:]
        newTracked.reserveCapacity(items.count)
        var drawn: [[DisplayListItem]] = []
        drawn.reserveCapacity(items.count)
        var nextSources: [MatchedGeometryKey: (key: Key, frame: LayoutRect, anchor: UnitPoint)] = [:]
        for (index, item) in items.enumerated() {
            let key = keys[index]
            var entry = Tracked(item: item, motion: nil)
            if var previous = tracked[key] {
                let scrollDelta = scrollOffsets[index]
                if scrollDelta.x != 0 || scrollDelta.y != 0 {
                    previous.item.frame.x += scrollDelta.x
                    previous.item.frame.y += scrollDelta.y
                    if previous.motion != nil {
                        previous.motion!.fromRect.origin.x += scrollDelta.x
                        previous.motion!.fromRect.origin.y += scrollDelta.y
                    }
                }
                entry.motion = previous.motion
                if hasChanged(previous.item, item) {
                    if isContinuousTransaction || tracksVelocityTransaction, let prevTime = lastTime {
                        let dt = time - prevTime
                        if dt > 0.0001 && dt < 0.5 {
                            trackedVelocities[key] = (
                                (item.frame.x - previous.item.frame.x) / dt,
                                (item.frame.y - previous.item.frame.y) / dt
                            )
                        }
                    }
                    entry.motion = animations[index].map { animation in
                        let now = frame(of: previous, at: time)
                        var initialVelocity = 0.0
                        if let vel = trackedVelocities.removeValue(forKey: key) {
                            let dx = item.frame.x - now.rect.origin.x
                            let dy = item.frame.y - now.rect.origin.y
                            let distSq = dx * dx + dy * dy
                            if distSq > 1 {
                                initialVelocity = max(-10, min(10, (vel.dx * dx + vel.dy * dy) / distSq))
                            }
                        }
                        let transition = item.contentTransition?.kind
                        let from: DisplayListContent? = transition == .identity ? item.content : now.content
                        var isSymbol = false
                        if case .symbolEffect? = transition { isSymbol = true }
                        // What a canvas draws changes at once, however it moves.
                        if case .picture? = item.content {
                            return Motion(fromRect: now.rect, fromContent: item.content, fromOpacity: now.opacity,
                                          animation: animation, start: time, initialVelocity: initialVelocity)
                        }
                        let crossfades = (transition == .opacity || isSymbol || numericDirection(from, item) != nil)
                            && from != item.content
                        let fromShape = now.shape
                        let shapeBlends = fromShape.flatMap { from in
                            item.animatableShape.flatMap { from.blended(to: $0, 0) }
                        } != nil
                        let replaced = shapeBlends || (!crossfades && canBlend(from, item.content)) ? nil : from
                        return Motion(
                            fromRect: now.rect, fromContent: from, fromOpacity: now.opacity,
                            replaced: replaced, fromShape: shapeBlends ? fromShape : nil, animation: animation,
                            start: time, initialVelocity: initialVelocity)
                    }
                }
            } else if hasDrawn, !carried.contains(index), isVisible(item), let animation = animations[index] {
                entry.motion = Motion(
                    fromRect: rect(of: item), fromContent: item.content, fromOpacity: returningItems[item.identity] ?? 0,
                    animation: animation, start: time)
            }

            if let match = item.matchedGeometry, match.isSource {
                var matchedFrame = rect(of: item)
                if tracked[key] == nil, let previous = matchedSources[match.key], previous.key != key,
                   let animation = animations[index] {
                    let start = match.transform(from: matchedFrame, to: previous.frame, sourceAnchor: previous.anchor)
                    entry.motion = Motion(fromRect: matchedFrame, fromContent: .beginTransform(start), fromOpacity: 1,
                                          animation: animation, start: time)
                }
                if let motion = entry.motion,
                   case let .beginTransform(from)? = motion.fromContent {
                    let fraction = motion.animation.evaluate(from: 0, to: 1, initialVelocity: 0, time: time - motion.start).value
                    let transform = from.blended(with: _ViewTransform(), fraction)
                    let matrix = transform.matrix(origin: matchedFrame.origin, size: matchedFrame.size)
                    let origin = matrix.projected(matchedFrame.origin)
                    matchedFrame = LayoutRect(x: origin.x, y: origin.y, width: matchedFrame.width * transform.scaleX,
                                              height: matchedFrame.height * transform.scaleY)
                }
                nextSources[match.key] = (key, matchedFrame, match.anchor)
            }

            if entry.motion == nil {
                newTracked[key] = entry
                drawn.append([item])
            } else {
                let now = frame(of: entry, at: time)
                if now.isFinished {
                    entry.motion = nil
                }
                newTracked[key] = entry
                drawn.append(draw(item, as: now))
            }
        }

        followGroups(items, keys: keys, tracked: newTracked, drawn: &drawn)
        arrive(&drawn, ranges, of: items, at: time)

        tracked = newTracked
        matchedSources = nextSources
        order = keys
        hasMotions = newTracked.values.contains { $0.motion != nil }
        hasDrawn = true
        return merged(drawn, keys: keys, at: time)
    }

    /// Takes `items` as they are, when nothing is moving and nothing in them starts to. Most lists are like that, and
    /// matching their items with the ones before is most of the work.
    private mutating func settle(_ items: [DisplayListItem], animation: Animation?) -> Bool {
        guard animation == nil, !isAnimating else { return false }
        if let settled, settled.hasSameStorage(as: items) { return true }
        var scopes: [ObjectIdentifier: AnimationScope] = [:]
        var present = Set<ObjectIdentifier>()
        var sources: [Int] = []
        for index in items.indices {
            switch items[index].content {
            case .beginAnimation(let scope)?:
                guard scope.value != nil, scope.transform == nil else { return false }
                let key = ObjectIdentifier(scope.identity)
                if let before = scopeValues[key]?.value, !scope.isSame(before) { return false }
                scopes[key] = scope
            case .beginTransition(let scope)?:
                present.insert(ObjectIdentifier(scope.identity))
            default:
                break
            }
            if items[index].matchedGeometry?.isSource == true { sources.append(index) }
        }
        // A view with a transition that comes or goes may bring its own animation.
        guard !hasDrawn || present == transitions else { return false }

        var nextSources: [MatchedGeometryKey: (key: Key, frame: LayoutRect, anchor: UnitPoint)] = [:]
        if !sources.isEmpty {
            let keys = keys(of: items)
            for index in sources {
                guard let match = items[index].matchedGeometry else { continue }
                nextSources[match.key] = (keys[index], rect(of: items[index]), match.anchor)
            }
        }
        matchedSources = nextSources
        scopeValues = scopes
        transitions = present
        settled = items
        tracked = [:]
        order = []
        hasDrawn = true
        return true
    }

    /// Tracks the items of the last list, when it was taken as it was.
    private mutating func trackSettled() {
        guard let items = settled else { return }
        settled = nil
        order = keys(of: items)
        tracked = Dictionary(uniqueKeysWithValues: zip(order, items.lazy.map { Tracked(item: $0, motion: nil) }))
    }

    /// Where each view with a transition begins and ends in the list.
    private func transitionRanges(of items: [DisplayListItem]) -> [(ObjectIdentifier, ClosedRange<Int>)] {
        var open: [(ObjectIdentifier?, Int)] = []
        var ranges: [(ObjectIdentifier, ClosedRange<Int>)] = []
        for (index, item) in items.enumerated() {
            switch item.content {
            case .beginTransition(let scope)?:
                open.append((ObjectIdentifier(scope.identity), index))
            case .beginClip?, .beginMask?, .beginBlend?, .beginShadow?, .beginBlur?, .beginColorMatrix?, .beginFilter?, .beginGroup?, .beginOpacity?, .beginScale?, .beginTransform?, .beginAnimation?:
                open.append((nil, index))
            case .endEffect?:
                if let (identity, start) = open.popLast(), let identity {
                    ranges.append((identity, start...index))
                }
            default:
                break
            }
        }
        return ranges
    }

    /// Starts the arrival of the views with a transition that were not in the last list, and returns them.
    private mutating func start(
        _ ranges: [(ObjectIdentifier, ClosedRange<Int>)], of items: [DisplayListItem], animations: [Animation?],
        at time: Double
    ) -> Set<ObjectIdentifier> {
        var new = Set<ObjectIdentifier>()
        for (identity, range) in ranges where hasDrawn && !transitions.contains(identity) {
            new.insert(identity)
            guard case .beginTransition(let scope)? = items[range.lowerBound].content else { continue }
            let plan = TransitionPlan(scope.transition, arriving: true)
            guard plan.changesAnything, let animation = plan.animation ?? animations[range.lowerBound] else { continue }
            arrivals[identity] = Arrival(plan: plan, animation: animation, start: time, from: returning[identity] ?? 0)
        }
        transitions = Set(ranges.map(\.0))
        return new
    }

    private mutating func arrive(
        _ drawn: inout [[DisplayListItem]], _ ranges: [(ObjectIdentifier, ClosedRange<Int>)],
        of items: [DisplayListItem], at time: Double
    ) {
        for (identity, range) in ranges {
            guard let arrival = arrivals[identity] else { continue }
            let progress = arrival.animation.evaluate(from: 0, to: 1, initialVelocity: 0, time: time - arrival.start)
            if progress.isFinished {
                arrivals[identity] = nil
            } else {
                arrival.plan.apply(arrival.from + (1 - arrival.from) * progress.value, to: &drawn, in: range, bounds: items[range.lowerBound])
            }
        }
        arrivals = arrivals.filter { transitions.contains($0.key) }
    }

    private func keys(of items: [DisplayListItem]) -> [Key] {
        var ordinals: [Key: Int] = [:]
        return items.map { item in
            var key = Key(identity: item.identity, payload: item.payload, ordinal: 0)
            key.ordinal = ordinals[key, default: 0]
            ordinals[Key(identity: item.identity, payload: item.payload, ordinal: 0)] = key.ordinal + 1
            return key
        }
    }

    private var scrollPositions: [UInt64: LayoutPoint] = [:]

    /// Scroll translation delta `(prevPos - curPos)` for each item from any enclosing `ScrollView`s.
    private mutating func scrollDeltas(of items: [DisplayListItem]) -> [LayoutPoint] {
        var stack: [LayoutPoint] = []
        var total = LayoutPoint.zero
        var pending: LayoutPoint? = nil
        var seen: [UInt64: LayoutPoint] = [:]
        var result: [LayoutPoint] = []
        result.reserveCapacity(items.count)
        for item in items {
            switch item.content {
            case .hitRegion(let region)? where region.kind == .scroll:
                if let pos = region.scrollPosition {
                    seen[region.id] = pos
                    if let prev = scrollPositions[region.id] {
                        pending = LayoutPoint(x: prev.x - pos.x, y: prev.y - pos.y)
                    } else {
                        pending = .zero
                    }
                }
            case .beginClip?, .beginOpacity?:
                let delta = pending ?? .zero
                pending = nil
                stack.append(delta)
                total.x += delta.x
                total.y += delta.y
            case .beginAnimation?, .beginMask?, .beginBlend?, .beginShadow?, .beginBlur?, .beginColorMatrix?, .beginFilter?, .beginGroup?, .beginScale?, .beginTransform?, .beginTransition?:
                pending = nil
                stack.append(.zero)
            case .endEffect?:
                pending = nil
                if let popped = stack.popLast() {
                    total.x -= popped.x
                    total.y -= popped.y
                }
            default:
                pending = nil
            }
            result.append(total)
        }
        scrollPositions = seen
        return result
    }

    /// The animation that applies to each item: the transaction's, unless a scope around it says otherwise.
    private mutating func animations(of items: [DisplayListItem], transaction: Animation?) -> [Animation?] {
        var open: [Animation?] = [transaction]
        // The animation around each scope that leaves the view inside as it is, and how deep it is.
        var isolated: [(depth: Int, around: Animation?)] = []
        var seen: [ObjectIdentifier: AnimationScope] = [:]
        let result = items.map { item -> Animation? in
            let around = open[open.count - 1]
            switch item.content {
            case .beginAnimation(let scope)?:
                let key = ObjectIdentifier(scope.identity)
                let applies: Bool
                if scope.value == nil {
                    applies = true
                } else if let before = scopeValues[key]?.value {
                    applies = !scope.isSame(before)
                } else {
                    applies = false
                }
                seen[key] = scope
                if scope.role == .effects { isolated.append((open.count, around)) }
                if scope.role == .content, let outer = isolated.last {
                    open.append(outer.around)
                } else if scope.transform != nil, !applies {
                    open.append(around)
                } else if let transform = scope.transform {
                    var outside = Transaction(animation: around)
                    outside.values = transactionValues
                    open.append(transform(outside))
                } else {
                    open.append(applies ? scope.animation : around)
                }
            case .beginClip?, .beginMask?, .beginBlend?, .beginShadow?, .beginBlur?, .beginColorMatrix?, .beginFilter?, .beginGroup?, .beginOpacity?, .beginScale?, .beginTransform?, .beginTransition?:
                open.append(around)
            case .endEffect?:
                if open.count > 1 { open.removeLast() }
                if let last = isolated.last, last.depth >= open.count { isolated.removeLast() }
            default:
                break
            }
            return open[open.count - 1]
        }
        scopeValues = seen
        return result
    }

    /// Turns the items of the last list that are not in the new one into ghosts.
    private mutating func removeItems(notIn keys: Set<Key>, following new: [(Key, Animation?)], at time: Double) {
        // A ghost whose items are back is no longer needed. They go on from where they are.
        returning = [:]
        returningItems = [:]
        ghosts.removeAll { ghost in
            let identities = Set(ghost.items.map(\.identity))
            guard keys.contains(where: { identities.contains($0.identity) }) else { return false }
            let left = 1 - ghost.animation.evaluate(from: 0, to: 1, initialVelocity: 0, time: time - ghost.start).value
            if case .beginTransition(let scope)? = ghost.items.first?.content {
                returning[ObjectIdentifier(scope.identity)] = left
            } else {
                for identity in identities { returningItems[identity] = ghost.opacity * left }
            }
            return true
        }
        let animationAfter = Dictionary(new.map { ($0.0, $0.1) }, uniquingKeysWith: { first, _ in first })

        let transactionAnimation = transactionAnimation
        var survivor: Key?
        var run: [DisplayListItem] = []
        var views: Set<ObjectIdentifier> = []
        func leave(_ part: [DisplayListItem]) {
            // The animation around the place they left.
            var animation = survivor.flatMap { animationAfter[$0] ?? nil } ?? transactionAnimation
            var plan: TransitionPlan?
            if case .beginTransition(let scope)? = part.first?.content {
                plan = TransitionPlan(scope.transition, arriving: false)
                animation = plan?.animation ?? animation
            }
            guard let animation, plan?.changesAnything ?? true, part.contains(where: isVisible) else { return }
            departures += 1
            ghosts.append(Ghost(
                items: part, after: survivor, opacity: 1, animation: animation, start: time, plan: plan, views: views,
                number: departures))
        }
        func finishRun() {
            defer { run = [] }
            views = Set(run.compactMap { item in
                if case .lifecycle(let marker)? = item.content { ObjectIdentifier(marker.identity) } else { nil }
            })
            var items = run.filter { $0.content.map(isDrawn) ?? false }
            if !isBalanced(items) {
                items = items.filter(isVisible)
            }
            // Each view with a transition leaves its own way, the rest together.
            var rest: [DisplayListItem] = []
            var index = 0
            while index < items.count {
                guard case .beginTransition? = items[index].content else {
                    rest.append(items[index])
                    index += 1
                    continue
                }
                var depth = 0
                var end = index
                repeat {
                    if items[end].content == .endEffect { depth -= 1 } else if isBegin(items[end]) { depth += 1 }
                    end += 1
                } while depth > 0 && end < items.count
                leave(rest)
                rest = []
                leave(Array(items[index..<end]))
                index = end
            }
            leave(rest)
        }
        for key in order {
            if keys.contains(key) {
                finishRun()
                survivor = key
            } else if let entry = tracked[key] {
                let now = frame(of: entry, at: time)
                var item = entry.item
                item.frame = now.rect.origin
                item.size = now.rect.size
                item.content = now.content
                run.append(item)
            }
        }
        finishRun()
        ghosts.removeAll { ghost in
            ghost.animation.evaluate(from: 0, to: 1, initialVelocity: 0, time: time - ghost.start).isFinished
        }
    }

    /// How much of the views and of the items that came back while they left there still was.
    private var returning: [ObjectIdentifier: Double] = [:]
    private var returningItems: [UInt32: Double] = [:]

    private var transactionAnimation: Animation?
    /// The values under transaction keys of the change being drawn.
    private var transactionValues = TransactionValues()
    /// What to run once the animations under way are done.
    private var completions = TransactionCompletions()

    /// The drawn items of the new list with the ghosts in the places they left.
    private func merged(_ drawn: [[DisplayListItem]], keys: [Key], at time: Double) -> [DisplayListItem] {
        guard !ghosts.isEmpty else { return drawn.flatMap { $0 } }
        var following: [Key?: [DisplayListItem]] = [:]
        let present = Set(keys)
        for ghost in ghosts {
            let progress = ghost.animation.evaluate(from: 0, to: 1, initialVelocity: 0, time: time - ghost.start)
            let after = ghost.after.flatMap { present.contains($0) ? $0 : nil }
            if let plan = ghost.plan, let bounds = ghost.items.first {
                var groups = ghost.items.map { [$0] }
                plan.apply(1 - progress.value, to: &groups, in: 0...(groups.count - 1), bounds: bounds)
                following[after, default: []] += groups.flatMap { $0 }
            } else {
                following[after, default: []] += faded(ghost.items, to: ghost.opacity * (1 - progress.value))
            }
        }
        var result = following[nil] ?? []
        for (index, items) in drawn.enumerated() {
            result += items
            result += following[keys[index]] ?? []
        }
        return result
    }

    /// Moves what does not move on its own inside a geometry group by as much as the group is still off its place,
    /// so a view that arrives in a moving group, or stays put in it, moves with it.
    private func followGroups(
        _ items: [DisplayListItem], keys: [Key], tracked: [Key: Tracked], drawn: inout [[DisplayListItem]]
    ) {
        // How far the innermost group around each open effect is from its place.
        var displacement: [(x: Double, y: Double)] = []
        for (index, item) in items.enumerated() {
            let current = displacement.last ?? (0, 0)
            let movesOnItsOwn = tracked[keys[index]]?.motion.map { $0.fromRect.origin != item.frame } ?? false
            if !movesOnItsOwn, current != (0, 0) {
                for part in drawn[index].indices {
                    drawn[index][part].frame.x += current.x
                    drawn[index][part].frame.y += current.y
                }
            }
            switch item.content {
            case .beginTransform(let transform)? where transform.isGeometryGroup:
                let drawnAt = drawn[index].first?.frame ?? item.frame
                displacement.append((drawnAt.x - item.frame.x, drawnAt.y - item.frame.y))
            case .beginClip?, .beginMask?, .beginBlend?, .beginShadow?, .beginBlur?, .beginColorMatrix?, .beginFilter?, .beginGroup?, .beginOpacity?, .beginScale?,
                 .beginTransform?, .beginAnimation?, .beginTransition?:
                displacement.append(current)
            case .endEffect?:
                if !displacement.isEmpty { displacement.removeLast() }
            default:
                break
            }
        }
    }

    private func frame(of entry: Tracked, at time: Double) -> Frame {
        var result = Frame(rect: rect(of: entry.item), content: entry.item.content, shape: entry.item.animatableShape)
        guard let motion = entry.motion else { return result }
        let progress = motion.animation.evaluate(from: 0, to: 1, initialVelocity: motion.initialVelocity, time: time - motion.start)
        guard !progress.isFinished else { return result }
        func between(_ from: Double, _ to: Double) -> Double {
            from + (to - from) * progress.value
        }
        let target = result.rect
        result.isFinished = false
        result.rect = LayoutRect(
            origin: LayoutPoint(
                x: between(motion.fromRect.origin.x, target.origin.x),
                y: between(motion.fromRect.origin.y, target.origin.y)),
            size: LayoutSize(
                width: between(motion.fromRect.size.width, target.size.width),
                height: between(motion.fromRect.size.height, target.size.height)))
        result.opacity = between(motion.fromOpacity, 1)
        if let replaced = motion.replaced {
            result.replaced = replaced
            result.opacity = progress.value
        } else if let fromShape = motion.fromShape, let toShape = result.shape,
                  let (shape, path) = fromShape.blended(to: toShape, progress.value),
                  case let .path(description, r, g, b, a, isStroke, width, _)? = result.content {
            // The shape is drawn again with its data that far along.
            var color = (r, g, b, a)
            if case let .path(_, r0, g0, b0, a0, _, _, _)? = motion.fromContent {
                color = DisplayListContent.mixed((r0, g0, b0, a0), color, progress.value)
            }
            result.shape = shape
            result.rect = path.boundingRect
            result.content = .path(description: description, colorRed: color.0, colorGreen: color.1,
                                   colorBlue: color.2, colorAlpha: color.3, isStroke: isStroke, lineWidth: width,
                                   elements: path.elements)
        } else if let from = motion.fromContent, let to = result.content {
            result.content = from.blended(with: to, progress.value)
        }
        return result
    }

    private func draw(_ item: DisplayListItem, as frame: Frame) -> [DisplayListItem] {
        let size = item.size
        var item = item
        item.frame = frame.rect.origin
        item.size = frame.rect.size
        item.content = frame.content
        if case .picture(let picture)? = frame.content, size != item.size {
            item.content = .picture(picture.drawn(in: item.size))
        }
        guard isVisible(item) else { return [item] }
        if frame.replaced == nil, frame.opacity >= 1 { return [item] }
        var result: [DisplayListItem] = []
        if let replaced = frame.replaced {
            var old = item
            old.content = replaced
            if let direction = numericDirection(replaced, item) {
                var clip = item
                clip.content = .beginClip(cornerRadius: 0, isEllipse: false, antialiased: false)
                var end = clip
                end.content = .endEffect
                let distance = item.size.height * direction
                old.frame.y -= distance * frame.opacity
                item.frame.y += distance * (1 - frame.opacity)
                return [clip] + faded([old], to: 1 - frame.opacity) + faded([item], to: frame.opacity) + [end]
            }
            result += faded([old], to: 1 - frame.opacity)
        }
        return result + faded([item], to: frame.opacity)
    }

    private func numericDirection(_ previous: DisplayListContent?, _ next: DisplayListItem) -> Double? {
        guard case let .numericText(_, countsDown)? = next.contentTransition?.kind,
              case let .text(old, _, _, _, _, _, _, _, _)? = previous,
              case let .text(new, _, _, _, _, _, _, _, _)? = next.content,
              old != new, old.contains(where: \.isNumber), new.contains(where: \.isNumber) else { return nil }
        if let countsDown { return countsDown ? -1 : 1 }
        if let oldNumber = Double(old), let newNumber = Double(new) { return newNumber < oldNumber ? -1 : 1 }
        return 1
    }

    private func faded(_ items: [DisplayListItem], to opacity: Double) -> [DisplayListItem] {
        guard opacity < 1, let first = items.first else { return items }
        var begin = first
        begin.content = .beginOpacity(opacity)
        var end = first
        end.content = .endEffect
        return [begin] + items + [end]
    }

    private func rect(of item: DisplayListItem) -> LayoutRect {
        LayoutRect(origin: item.frame, size: item.size)
    }

    private func hasChanged(_ old: DisplayListItem, _ new: DisplayListItem) -> Bool {
        if old.frame != new.frame || old.size != new.size || old.textStyle != new.textStyle { return true }
        // Markers and regions are made anew on every render, and are not seen. How much an effect does is.
        switch new.content {
        case .picture?: if case .picture? = old.content { return false } else { return true }
        case .path?:
            if old.deferredPath != nil || new.deferredPath != nil {
                let oldElements: [Path.Segment]
                if let d = old.deferredPath { oldElements = d.resolve().elements }
                else if case let .path(_, _, _, _, _, _, _, e)? = old.content { oldElements = e }
                else { return true }
                let newElements: [Path.Segment]
                if let d = new.deferredPath { newElements = d.resolve().elements }
                else if case let .path(_, _, _, _, _, _, _, e)? = new.content { newElements = e }
                else { return true }
                if oldElements != newElements { return true }
                return old.content != new.content
            }
            return old.content != new.content
        case .beginOpacity?, .beginTransform?, .beginBlur?, .beginColorMatrix?, .beginFilter?: return old.content != new.content
        default: return isVisible(new) ? old.content != new.content : false
        }
    }

    /// Whether the content is part of the picture, either something seen or an effect on it.
    private func isDrawn(_ content: DisplayListContent) -> Bool {
        switch content {
        case .lifecycle, .hitRegion, .accessibility, .accessibilityEnd: false
        default: true
        }
    }

    /// Whether the item itself is seen.
    private func isVisible(_ item: DisplayListItem) -> Bool {
        guard item.isDrawing else { return false }
        if case .hitRegion? = item.content { return false }
        return true
    }

    private func isBegin(_ item: DisplayListItem) -> Bool {
        switch item.content {
        case .beginClip?, .beginMask?, .beginBlend?, .beginShadow?, .beginBlur?, .beginColorMatrix?, .beginFilter?, .beginGroup?, .beginOpacity?, .beginScale?, .beginTransform?, .beginAnimation?, .beginTransition?: true
        default: false
        }
    }

    private func isBalanced(_ items: [DisplayListItem]) -> Bool {
        var depth = 0
        for item in items {
            if isBegin(item) {
                depth += 1
            } else if item.content == .endEffect {
                depth -= 1
            }
            if depth < 0 { return false }
        }
        return depth == 0
    }

    /// Whether drawing the steps from one content to the other makes sense.
    private func canBlend(_ from: DisplayListContent?, _ to: DisplayListContent?) -> Bool {
        guard let from, let to else { return false }
        return from == to || from.blended(with: to, 0.5) != to
    }
}
