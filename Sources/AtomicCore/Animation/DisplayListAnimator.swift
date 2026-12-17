import AtomicGraph

/// Draws the steps between one display list and the next, see docs/DISENO-ANIMACIONES.md.
///
/// Items are matched between lists by their identity, their kind and their order among equals. A matched item that
/// changes with an animation moves there from where it is drawn now; without one it jumps.
@_spi(Host) public struct DisplayListAnimator {
    private struct Key: Hashable {
        var identity: UInt32
        var payload: Int
        var ordinal: Int
    }

    private struct Motion {
        var from: LayoutRect
        var animation: Animation
        var start: Double
    }

    /// Where each item of the last list is headed.
    private var targets: [Key: LayoutRect] = [:]
    private var motions: [Key: Motion] = [:]

    @_spi(Host) public init() {}

    /// Whether another frame would draw something different.
    @_spi(Host) public var isAnimating: Bool {
        !motions.isEmpty
    }

    /// The items to draw at `time` for the list `items`. `animation` is the one its changes were made with.
    @_spi(Host) public mutating func items(
        for items: [DisplayListItem], animation: Animation?, at time: Double
    ) -> [DisplayListItem] {
        var ordinals: [Key: Int] = [:]
        var newTargets: [Key: LayoutRect] = [:]
        var newMotions: [Key: Motion] = [:]
        var drawn = items

        for index in items.indices {
            let item = items[index]
            var key = Key(identity: item.identity, payload: item.payload, ordinal: 0)
            key.ordinal = ordinals[key, default: 0]
            ordinals[key] = key.ordinal + 1

            let target = LayoutRect(origin: item.frame, size: item.size)
            newTargets[key] = target
            guard let previous = targets[key] else { continue }
            var motion = motions[key]
            if previous != target {
                if let animation {
                    let current = motion.map { step($0, to: previous, at: time).rect } ?? previous
                    motion = Motion(from: current, animation: animation, start: time)
                } else {
                    motion = nil
                }
            }
            guard let motion else { continue }
            let now = step(motion, to: target, at: time)
            drawn[index].frame = now.rect.origin
            drawn[index].size = now.rect.size
            if !now.isFinished {
                newMotions[key] = motion
            }
        }

        targets = newTargets
        motions = newMotions
        return drawn
    }

    private func step(_ motion: Motion, to target: LayoutRect, at time: Double) -> (rect: LayoutRect, isFinished: Bool) {
        let progress = motion.animation.evaluate(from: 0, to: 1, initialVelocity: 0, time: time - motion.start)
        if progress.isFinished {
            return (target, true)
        }
        func between(_ from: Double, _ to: Double) -> Double {
            from + (to - from) * progress.value
        }
        let rect = LayoutRect(
            origin: LayoutPoint(
                x: between(motion.from.origin.x, target.origin.x),
                y: between(motion.from.origin.y, target.origin.y)),
            size: LayoutSize(
                width: between(motion.from.size.width, target.size.width),
                height: between(motion.from.size.height, target.size.height)))
        return (rect, false)
    }
}
