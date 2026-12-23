import AtomicGraph

/// The modifiers around a view that say how the changes inside them are animated, from the innermost out.
final class AnimationSurroundings {
    enum Kind { case all, effects }

    let outside: AnimationSurroundings?
    let kind: Kind
    /// Changes the transaction of the changes being drawn, whose seed it is given.
    private let change: (inout Transaction) -> Void

    init(_ outside: AnimationSurroundings?, kind: Kind = .all, change: @escaping (inout Transaction) -> Void) {
        self.outside = outside
        self.kind = kind
        self.change = change
    }

    /// The transaction for what is inside `surroundings`, from the one of the changes.
    static func transaction(_ given: Transaction, in surroundings: AnimationSurroundings?) -> Transaction {
        var chain: [AnimationSurroundings] = []
        var next = surroundings
        while let node = next {
            chain.append(node)
            next = node.outside
        }
        return chain.reversed().reduce(into: given) { $1.change(&$0) }
    }
}

extension ViewInputs {
    /// These inputs for what a modifier of the transaction surrounds.
    func surrounded(kind: AnimationSurroundings.Kind = .all, _ change: @escaping (inout Transaction) -> Void) -> ViewInputs {
        var inputs = self
        inputs.animations = AnimationSurroundings(animations, kind: kind, change: change)
        return inputs
    }

    /// These inputs for the view inside of `transaction(_:body:)`, which keeps the transaction from outside.
    func outsideOfEffects() -> ViewInputs {
        var inputs = self
        while let node = inputs.animations {
            inputs.animations = node.outside
            if node.kind == .effects { break }
        }
        return inputs
    }

    /// Whether `value` came with the changes being drawn.
    func whenChanged<Value: Equatable>(_ value: @escaping () -> Value) -> () -> Bool {
        guard let host = base.host else { return { false } }
        // Followed from the start, so that a change nobody looked at is not taken for one of now.
        let seed = owner.apply { Attribute(ChangeSeedRule(value: value, host: host)) }
        seed.setFlags(GraphHost.updateOutputsFlag.rawValue)
        let weak = WeakAttribute(seed)
        return { [weak host] in
            guard let host, let changed = weak.value else { return false }
            return changed == host.data.transactionSeed.value.value
        }
    }
}

/// The seed of the transaction a value last changed in, or `nil` when it has not.
private struct ChangeSeedRule<V: Equatable>: StatefulRule {
    typealias Value = UInt32?

    let current: () -> V
    weak var host: GraphHost?
    private var last: V?

    init(value: @escaping () -> V, host: GraphHost) {
        current = value
        self.host = host
    }

    mutating func updateValue() {
        let now = current()
        defer { last = now }
        guard let last else { return value = nil }
        guard last != now, let host else { return }
        value = Graph.withoutTracking { host.data.transactionSeed.value.value }
    }
}

extension Graph {
    /// What `body` reads does not make the rule being run follow it.
    static func withoutTracking<Value>(_ body: () -> Value) -> Value {
        let token = clearUpdate()
        defer { setUpdate(token) }
        return body()
    }
}

/// How far a value is from where it is going: what is left of each change on its way, together.
///
/// As in the system's, a change without an animation moves the value at once and what was on its way goes on, and one
/// with a spring takes over from the changes that are not springs.
struct ValueMotion<Data: VectorArithmetic> {
    private struct Change {
        var delta: Data
        var animation: Animation
        var start: Double
    }

    private(set) var target: Data
    private var changes: [Change] = []

    init(_ target: Data) { self.target = target }

    var isMoving: Bool { !changes.isEmpty }

    mutating func go(to target: Data, animation: Animation?, at time: Double) {
        let current = value(at: time)
        let delta = target - self.target
        self.target = target
        guard let animation, animation.duration > 0 else { return }
        if animation.isSpring, !changes.allSatisfy(\.animation.isSpring) {
            changes = [Change(delta: target - current, animation: animation, start: time)]
        } else {
            changes.append(Change(delta: delta, animation: animation, start: time))
        }
    }

    /// Where it is at `time`; forgets the changes that are over.
    mutating func value(at time: Double) -> Data {
        var result = target
        changes.removeAll { change in
            let progress = change.animation.evaluate(from: 0, to: 1, initialVelocity: 0, time: time - change.start)
            guard !progress.isFinished else { return true }
            var left = change.delta
            left.scale(by: 1 - progress.value)
            result -= left
            return false
        }
        return result
    }
}

private extension Animation {
    var isSpring: Bool {
        if case .spring = curve { true } else { false }
    }
}

/// A view or a modifier with the values it animates on their way, step by step, to the ones it was given.
private struct AnimatedValueRule<V: Animatable>: StatefulRule {
    typealias Value = V

    let source: Attribute<V>
    let tick: Attribute<UInt64>
    let surroundings: AnimationSurroundings?
    weak var host: GraphHost?
    private var motion: ValueMotion<V.AnimatableData>?

    init(source: Attribute<V>, tick: Attribute<UInt64>, inputs: ViewInputs) {
        self.source = source
        self.tick = tick
        surroundings = inputs.animations
        host = inputs.base.host
    }

    mutating func updateValue() {
        var current = source.value
        let target = current.animatableData
        guard var motion, let host, let now = host.animationTime else {
            motion = ValueMotion(target)
            return value = current
        }
        if target != motion.target {
            let given = Graph.withoutTracking {
                AnimationSurroundings.transaction(host.currentChangeTransaction, in: surroundings)
            }
            motion.go(to: target, animation: given.disablesAnimations ? nil : given.animation, at: now)
        }
        if motion.isMoving {
            current.animatableData = motion.value(at: now)
            if motion.isMoving {
                _ = tick.value
                host.keepMoving(WeakAttribute(tick))
            }
        }
        self.motion = motion
        value = current
    }
}

/// `source` with the values it animates on their way to the ones it is given, or `source` when it has none.
func animated<V>(_ source: Attribute<V>, inputs: ViewInputs) -> Attribute<V> {
    guard let kind = V.self as? any Animatable.Type, inputs.base.host != nil else { return source }
    func open<A: Animatable>(_ kind: A.Type) -> Attribute<V> {
        guard A.AnimatableData.self != EmptyAnimatableData.self else { return source }
        // `A` is `V`.
        let source = unsafeBitCast(source, to: Attribute<A>.self)
        let result = inputs.owner.apply {
            Attribute(AnimatedValueRule(source: source, tick: Attribute(value: UInt64(0)), inputs: inputs))
        }
        return unsafeBitCast(result, to: Attribute<V>.self)
    }
    return open(kind)
}
