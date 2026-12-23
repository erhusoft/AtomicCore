import AtomicGraph

/// Something inside a row of a lazy stack that may have changed since the row was made.
protocol Remembering: AnyObject {
    /// Whether making the row again would lose what this has.
    var remembersSomething: Bool { get }
}

/// An object that a view of the framework keeps as state, for which a new one may do as well.
public protocol _Replaceable: AnyObject {
    /// Whether it has nothing that a new one would lack.
    var _isReplaceable: Bool { get }
}

/// What a row of a lazy stack or grid would lose if it were made again. A row with nothing to lose is released when it
/// is far from what is shown.
final class RowMemory: Remembering {
    private struct Holder {
        weak var thing: (any Remembering)?
    }

    private var holders: [Holder] = []
    private var limit = 16

    func add(_ thing: any Remembering) {
        // What was in a part of the row that is gone takes no room for long.
        if holders.count >= limit {
            holders.removeAll { $0.thing == nil }
            limit = max(16, holders.count * 2)
        }
        holders.append(Holder(thing: thing))
    }

    var remembersSomething: Bool { holders.contains { $0.thing?.remembersSomething == true } }

    /// The memory of a row of a lazy stack inside this row.
    static func ofRow(in outer: RowMemory?) -> RowMemory {
        let memory = RowMemory()
        outer?.add(memory)
        return memory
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
