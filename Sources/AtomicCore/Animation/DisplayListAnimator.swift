import AtomicGraph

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
        var animation: Animation
        var start: Double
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
    }

    /// How an item is drawn at some instant.
    private struct Frame {
        var rect: LayoutRect
        var content: DisplayListContent?
        var opacity = 1.0
        var replaced: DisplayListContent?
        var isFinished = true
    }

    private var tracked: [Key: Tracked] = [:]
    private var order: [Key] = []
    private var ghosts: [Ghost] = []
    private var scopeValues: [ObjectIdentifier: AnimationScope] = [:]
    private var hasDrawn = false

    @_spi(Host) public init() {}

    /// Whether another frame would draw something different.
    @_spi(Host) public var isAnimating: Bool {
        !ghosts.isEmpty || tracked.values.contains { $0.motion != nil }
    }

    /// The items to draw at `time` for the list `items`. `animation` is the one its changes were made with.
    @_spi(Host) public mutating func items(
        for items: [DisplayListItem], animation: Animation?, at time: Double
    ) -> [DisplayListItem] {
        transactionAnimation = animation
        let keys = keys(of: items)
        let animations = animations(of: items, transaction: animation)
        removeItems(notIn: Set(keys), following: zip(keys, animations).map { ($0, $1) }, at: time)

        var newTracked: [Key: Tracked] = [:]
        var drawn: [[DisplayListItem]] = []
        for (index, item) in items.enumerated() {
            let key = keys[index]
            var entry = Tracked(item: item, motion: nil)
            if let previous = tracked[key] {
                entry.motion = previous.motion
                if hasChanged(previous.item, item) {
                    entry.motion = animations[index].map { animation in
                        let now = frame(of: previous, at: time)
                        let replaced = canBlend(now.content, item.content) ? nil : now.content
                        return Motion(
                            fromRect: now.rect, fromContent: now.content, fromOpacity: now.opacity,
                            replaced: replaced, animation: animation, start: time)
                    }
                }
            } else if hasDrawn, isVisible(item), let animation = animations[index] {
                entry.motion = Motion(
                    fromRect: rect(of: item), fromContent: item.content, fromOpacity: 0,
                    animation: animation, start: time)
            }

            let now = frame(of: entry, at: time)
            if now.isFinished {
                entry.motion = nil
            }
            newTracked[key] = entry
            drawn.append(draw(item, as: now))
        }

        tracked = newTracked
        order = keys
        hasDrawn = true
        return merged(drawn, keys: keys, at: time)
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

    /// The animation that applies to each item: the transaction's, unless a scope around it says otherwise.
    private mutating func animations(of items: [DisplayListItem], transaction: Animation?) -> [Animation?] {
        var open: [Animation?] = [transaction]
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
                open.append(applies ? scope.animation : around)
            case .beginClip?, .beginShadow?, .beginOpacity?:
                open.append(around)
            case .endEffect?:
                if open.count > 1 { open.removeLast() }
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
        // A ghost whose items are back is no longer needed.
        ghosts.removeAll { ghost in
            let identities = Set(ghost.items.map(\.identity))
            return keys.contains { identities.contains($0.identity) }
        }
        let animationAfter = Dictionary(new.map { ($0.0, $0.1) }, uniquingKeysWith: { first, _ in first })

        let transactionAnimation = transactionAnimation
        var survivor: Key?
        var run: [DisplayListItem] = []
        func finishRun() {
            defer { run = [] }
            // The animation around the place they left.
            let animation = survivor.flatMap { animationAfter[$0] ?? nil } ?? transactionAnimation
            guard let animation else { return }
            var items = run.filter { $0.content.map(isDrawn) ?? false }
            if !isBalanced(items) {
                items = items.filter(isVisible)
            }
            guard items.contains(where: isVisible) else { return }
            ghosts.append(Ghost(items: items, after: survivor, opacity: 1, animation: animation, start: time))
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

    private var transactionAnimation: Animation?

    /// The drawn items of the new list with the ghosts in the places they left.
    private func merged(_ drawn: [[DisplayListItem]], keys: [Key], at time: Double) -> [DisplayListItem] {
        guard !ghosts.isEmpty else { return drawn.flatMap { $0 } }
        var following: [Key?: [DisplayListItem]] = [:]
        let present = Set(keys)
        for ghost in ghosts {
            let progress = ghost.animation.evaluate(from: 0, to: 1, initialVelocity: 0, time: time - ghost.start)
            let after = ghost.after.flatMap { present.contains($0) ? $0 : nil }
            following[after, default: []] += faded(ghost.items, to: ghost.opacity * (1 - progress.value))
        }
        var result = following[nil] ?? []
        for (index, items) in drawn.enumerated() {
            result += items
            result += following[keys[index]] ?? []
        }
        return result
    }

    private func frame(of entry: Tracked, at time: Double) -> Frame {
        var result = Frame(rect: rect(of: entry.item), content: entry.item.content)
        guard let motion = entry.motion else { return result }
        let progress = motion.animation.evaluate(from: 0, to: 1, initialVelocity: 0, time: time - motion.start)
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
        } else if let from = motion.fromContent, let to = result.content {
            result.content = from.blended(with: to, progress.value)
        }
        return result
    }

    private func draw(_ item: DisplayListItem, as frame: Frame) -> [DisplayListItem] {
        var item = item
        item.frame = frame.rect.origin
        item.size = frame.rect.size
        item.content = frame.content
        guard isVisible(item) else { return [item] }
        var result: [DisplayListItem] = []
        if let replaced = frame.replaced {
            var old = item
            old.content = replaced
            result += faded([old], to: 1 - frame.opacity)
        }
        return result + faded([item], to: frame.opacity)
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
        if old.frame != new.frame || old.size != new.size { return true }
        // Markers and regions are made anew on every render, and are not seen.
        return isVisible(new) ? old.content != new.content : false
    }

    /// Whether the content is part of the picture, either something seen or an effect on it.
    private func isDrawn(_ content: DisplayListContent) -> Bool {
        switch content {
        case .lifecycle, .hitRegion, .beginAnimation: false
        default: true
        }
    }

    /// Whether the item itself is seen.
    private func isVisible(_ item: DisplayListItem) -> Bool {
        guard item.isDrawing else { return false }
        if case .hitRegion? = item.content { return false }
        return true
    }

    private func isBalanced(_ items: [DisplayListItem]) -> Bool {
        var depth = 0
        for item in items {
            switch item.content {
            case .beginClip?, .beginShadow?, .beginOpacity?: depth += 1
            case .endEffect?: depth -= 1
            default: break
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
