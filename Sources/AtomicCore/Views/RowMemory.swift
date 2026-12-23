import AtomicGraph

/// Something inside a row of a lazy stack that may have changed since the row was made.
protocol Remembering: AnyObject {
    /// Whether making the row again would lose what this has.
    var remembersSomething: Bool { get }
    /// Whether what this has cannot be given to the row that takes the place of its own, which has to stay then.
    var needsItsRow: Bool { get }
    /// Hears that its row is about to be released. This may be given to the one that takes its place.
    func leaveRow()
}

extension Remembering {
    var needsItsRow: Bool { false }
    func leaveRow() {}
}

/// An object that a view of the framework keeps as state, for which a new one may do as well.
public protocol _Replaceable: AnyObject {
    /// Whether it has nothing that a new one would lack.
    var _isReplaceable: Bool { get }
}

/// What a view of a row that is gone had, and where the view was.
struct KeptThing {
    /// The alternatives and elements that the view was in, from the outside in.
    let path: [RowScope.Step]
    let place: Int
    let order: Int
    /// Somebody else may still have it, such as an action that waits for something, and change it later.
    private(set) weak var thing: (any Remembering)?
    /// The same, when it remembers something: it lasts until the row is made again.
    let kept: (any Remembering)?

    init(_ thing: any Remembering, path: [RowScope.Step], place: Int, order: Int) {
        self.path = path
        self.place = place
        self.order = order
        self.thing = thing
        kept = thing.remembersSomething ? thing : nil
    }
}

/// What a row of a lazy stack would lose if it were made again.
///
/// When the row is far from what is shown, it is released, and what this has is kept for the row that takes its place.
final class RowMemory {
    private struct Holder {
        weak var thing: (any Remembering)?
        /// The view that has it, or `nil` when there is no telling which one will be in its place.
        let place: RowPlace?
        let order: Int
    }

    private var holders: [Holder] = []
    private var limit = 16

    func add(_ thing: any Remembering, at place: RowPlace? = nil, order: Int = 0) {
        // What was in a part of the row that is gone takes no room for long.
        if holders.count >= limit {
            holders.removeAll { $0.thing == nil }
            limit = max(16, holders.count * 2)
        }
        holders.append(Holder(thing: thing, place: place, order: order))
    }

    var remembersSomething: Bool { holders.contains { $0.thing?.remembersSomething == true } }

    /// Whether the row has something that would be lost without it.
    var needsRow: Bool {
        holders.contains { holder in
            guard let thing = holder.thing else { return false }
            return holder.place == nil ? thing.remembersSomething : thing.needsItsRow
        }
    }

    /// What there is for the row that takes the place of this one, which is about to be released.
    func leave() -> [KeptThing] {
        holders.compactMap { holder in
            guard let thing = holder.thing, let place = holder.place, let path = place.scope.path else { return nil }
            thing.leaveRow()
            return KeptThing(thing, path: path, place: place.index, order: holder.order)
        }
    }
}

/// A part of a row of a lazy stack whose views are the same, in the same order, whenever it is made: the row itself, or
/// what is inside an alternative of a branch or an element of a `ForEach`.
final class RowScope {
    /// Which of the alternatives or elements of the view at `place` something is in.
    struct Step: Equatable {
        let place: Int
        let id: AnyHashable
    }

    let memory: RowMemory
    private let outer: RowScope?
    private let step: Step?
    fileprivate let depth: Int
    /// Where its views are. When it is gone, so are they.
    private let subgraph: Subgraph
    private var count = 0
    private var before: [KeptThing]

    /// - Parameter before: What the row had the last time it was there.
    convenience init(_ memory: RowMemory, subgraph: Subgraph, before: [KeptThing]) {
        self.init(memory, outer: nil, step: nil, subgraph: subgraph, before: before)
    }

    fileprivate init(_ memory: RowMemory, outer: RowScope?, step: Step?, subgraph: Subgraph, before: [KeptThing]) {
        self.memory = memory
        self.outer = outer
        self.step = step
        self.subgraph = subgraph
        self.before = before
        depth = outer.map { $0.depth + 1 } ?? 0
    }

    /// The place of the next view, which has to be asked for when the view is made and not later.
    func next() -> RowPlace {
        let index = count
        count += 1
        var own: [KeptThing] = [], inside: [KeptThing] = []
        if !before.isEmpty {
            for thing in before {
                if thing.path.count == depth, thing.place == index { own.append(thing) }
                if thing.path.count > depth, thing.path[depth].place == index { inside.append(thing) }
            }
            if !own.isEmpty || !inside.isEmpty {
                before.removeAll { ($0.path.count == depth ? $0.place : $0.path[depth].place) == index }
            }
        }
        return RowPlace(scope: self, index: index, own: own, inside: inside)
    }

    /// The steps to it from its row, unless a part around it is gone.
    fileprivate var path: [Step]? {
        var steps: [Step] = []
        steps.reserveCapacity(depth)
        var scope: RowScope? = self
        while let current = scope {
            guard current.subgraph.isValid else { return nil }
            if let step = current.step { steps.append(step) }
            scope = current.outer
        }
        steps.reverse()
        return steps
    }

    fileprivate static func inside(_ place: RowPlace, id: AnyHashable, subgraph: Subgraph, before: [KeptThing]) -> RowScope {
        RowScope(place.scope.memory, outer: place.scope, step: Step(place: place.index, id: id), subgraph: subgraph,
                 before: before)
    }
}

/// Where a view is in a row of a lazy stack, with what there was in the same place when the row was there before.
struct RowPlace {
    fileprivate let scope: RowScope
    fileprivate let index: Int
    /// Of the view itself, and of what is inside its alternatives or elements.
    private var own: [KeptThing], inside: [KeptThing]

    fileprivate init(scope: RowScope, index: Int, own: [KeptThing], inside: [KeptThing]) {
        self.scope = scope
        self.index = index
        self.own = own
        self.inside = inside
    }

    var memory: RowMemory { scope.memory }

    /// What the view had, in the `order` of its properties.
    func before(_ order: Int) -> (any Remembering)? { own.first { $0.order == order }?.thing }

    /// Notes what the view has now.
    func add(_ thing: any Remembering, order: Int) { memory.add(thing, at: self.forgotten, order: order) }

    /// The part for the alternative or element `id`, which is in `subgraph`.
    func scope(for id: AnyHashable, subgraph: Subgraph) -> RowScope {
        .inside(self, id: id, subgraph: subgraph,
                before: inside.isEmpty ? [] : inside.filter { $0.path[scope.depth].id == id })
    }

    /// Lets go of what was not taken: what comes later begins afresh.
    mutating func forget() {
        own = []
        inside = []
    }

    private var forgotten: RowPlace {
        var place = self
        place.forget()
        return place
    }
}

/// Whether `value` has an object that may change without whoever holds it knowing. When it takes long to tell, it is
/// taken for granted.
func holdsObject(_ value: Any) -> Bool {
    var stack: [Any] = [value]
    var steps = 0
    while let current = stack.popLast() {
        if current is String || current is any BinaryInteger || current is any BinaryFloatingPoint || current is Bool { continue }
        steps += 1
        guard steps < 100 else { return true }
        let mirror = Mirror(reflecting: current)
        if mirror.displayStyle == .class {
            if let current = current as? any _Replaceable, current._isReplaceable { continue }
            return true
        }
        for child in mirror.children { stack.append(child.value) }
    }
    return false
}
