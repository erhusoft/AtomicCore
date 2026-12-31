import Foundation

/// How far the content of a scroll view is past its ends: it follows the fingers little once there is no more to show,
/// and goes back by itself when they leave it, or when what is left of a throw reaches the end. The numbers are those
/// measured in SwiftUI on a Mac [O].
struct ScrollBounce {
    /// The content moves this part of what the fingers do.
    private static let give = 0.05
    /// How fast it goes back, per second, and how much of the speed it had counts.
    private static let decay = 12.5, push = 0.31
    /// Fingers that rest longer than this before they leave do not throw anything.
    private static let restTime = 0.15

    private struct Rebound {
        let start: Double
        let from: LayoutPoint
        /// In points per second, as the offset goes.
        let velocity: LayoutPoint

        func place(at time: Double) -> LayoutPoint {
            let elapsed = max(0, time - start), fall = exp(-ScrollBounce.decay * elapsed)
            func place(_ from: Double, _ velocity: Double) -> Double {
                (from + velocity * ScrollBounce.push * elapsed) * fall
            }
            return LayoutPoint(x: place(from.x, velocity.x), y: place(from.y, velocity.y))
        }
    }

    /// How far it is held past its ends: less than zero before the beginning, more than zero after the end.
    private var held = LayoutPoint.zero
    private var rebound: Rebound?
    private var last: (time: Double, velocity: LayoutPoint)?
    /// Whether what is left of the throw that made it go back is to be ignored.
    private var ignoresMomentum = false

    var isGoingBack: Bool { rebound != nil }
    /// Whether what the fingers do is for it, wherever else there is something to scroll.
    var holdsWheel: Bool { held != .zero || rebound != nil || ignoresMomentum }

    /// How far past its ends the content is at `time`, in whole pixels.
    func stretch(at time: Double?, displayScale: Double) -> LayoutPoint {
        let scale = displayScale > 0 ? displayScale : 1
        guard let rebound else {
            return LayoutPoint(x: (held.x * scale).rounded(.towardZero) / scale, y: (held.y * scale).rounded(.towardZero) / scale)
        }
        let place = rebound.place(at: time ?? rebound.start)
        return LayoutPoint(x: (place.x * scale).rounded() / scale, y: (place.y * scale).rounded() / scale)
    }

    /// How fast the offset was moving when the fingers left at `time`.
    func velocity(at time: Double) -> LayoutPoint {
        guard let last, time - last.time < Self.restTime else { return .zero }
        return last.velocity
    }

    /// Hears that the offset was asked to move by `movement` at `time`.
    mutating func follow(_ movement: LayoutPoint, at time: Double) {
        guard movement != .zero else { return }
        let elapsed = last.map { time - $0.time } ?? 0
        // The first one after a rest says nothing of how long it took.
        let step = elapsed > 0.001 && elapsed < Self.restTime ? elapsed : 1.0 / 60
        last = (time, LayoutPoint(x: movement.x / step, y: movement.y / step))
    }

    /// Whether the content is past an end along the axis of `movement`.
    func isStretched(along movement: LayoutPoint) -> Bool {
        let place = rebound == nil ? held : rebound!.from
        return movement.x != 0 && place.x != 0 || movement.y != 0 && place.y != 0
    }

    /// The fingers take the content where it is on its way back.
    mutating func grab(at time: Double) {
        ignoresMomentum = false
        guard let rebound else { return }
        held = rebound.place(at: time)
        self.rebound = nil
    }

    /// Pulls the content past its ends, or back to them: it stops there.
    mutating func pull(_ movement: LayoutPoint) {
        func pulled(_ place: Double, _ movement: Double) -> Double {
            let next = place + movement * Self.give
            return place * next < 0 || abs(next) < 0.0001 ? 0 : next
        }
        held = LayoutPoint(x: pulled(held.x, movement.x), y: pulled(held.y, movement.y))
    }

    /// Lets the content go at `time`, with the speed it had.
    mutating func release(velocity: LayoutPoint, at time: Double) {
        // The one along the way it mostly moves.
        let main = abs(velocity.y) >= abs(velocity.x) ? LayoutPoint(x: 0, y: velocity.y) : LayoutPoint(x: velocity.x, y: 0)
        /// What a speed takes it to, at most.
        let reach = max(abs(main.x), abs(main.y)) * Self.push / (Self.decay * exp(1))
        guard held != .zero || reach >= 1 else { return }
        rebound = Rebound(start: time, from: held, velocity: main)
        held = .zero
        ignoresMomentum = true
    }

    /// Hears that what was left of the throw is over.
    mutating func endMomentum() { ignoresMomentum = false }

    /// Ends the way back once there is nothing left of it, and returns whether it did.
    mutating func settle(at time: Double) -> Bool {
        guard let rebound, time - rebound.start > 0.08 else { return false }
        let place = rebound.place(at: time)
        guard abs(place.x) < 0.5, abs(place.y) < 0.5 else { return false }
        self.rebound = nil
        return true
    }

    /// Puts the content at its ends at once.
    mutating func cancel() {
        held = .zero
        rebound = nil
    }
}
