/// One way a gesture made of taps can end: after `count` taps in a row, it does `fire`.
struct _TapAlternative {
    var count: Int
    var fire: () -> Void
}

/// A gesture made of taps, which can say how it ends.
protocol _TapComposed {
    associatedtype Value

    /// The ways it can end, the one it prefers first, each handing its value to `ending`. `nil` when it is not made of
    /// taps alone.
    func _tapAlternatives(ending: @escaping (Value) -> Void) -> [_TapAlternative]?
}

/// The ways `gesture` can end, if it is made of taps alone.
func tapAlternatives<G: Gesture>(of gesture: G, ending: @escaping (G.Value) -> Void) -> [_TapAlternative]? {
    guard let composed = gesture as? any _TapComposed else { return nil }
    func open<C: _TapComposed>(_ composed: C) -> [_TapAlternative]? {
        // `composed` is `gesture`, so its value is the gesture's.
        composed._tapAlternatives { ending($0 as! G.Value) }
    }
    return open(composed)
}

extension TapGesture: _TapComposed {
    func _tapAlternatives(ending: @escaping (()) -> Void) -> [_TapAlternative]? {
        [_TapAlternative(count: max(1, count), fire: { ending(()) })]
    }
}

extension _EndedGesture: _TapComposed {
    func _tapAlternatives(ending: @escaping (Value) -> Void) -> [_TapAlternative]? {
        tapAlternatives(of: gesture) { value in
            action(value)
            ending(value)
        }
    }
}

extension _ChangedGesture: _TapComposed {
    /// A tap changes once, as it ends.
    func _tapAlternatives(ending: @escaping (Value) -> Void) -> [_TapAlternative]? {
        tapAlternatives(of: gesture) { value in
            action(value)
            ending(value)
        }
    }
}

extension _MapGesture: _TapComposed {
    func _tapAlternatives(ending: @escaping (Value) -> Void) -> [_TapAlternative]? {
        tapAlternatives(of: gesture) { ending(transform($0)) }
    }
}

extension AnyGesture: _TapComposed {
    func _tapAlternatives(ending: @escaping (Value) -> Void) -> [_TapAlternative]? {
        taps(ending)
    }
}

extension ExclusiveGesture: _TapComposed {
    /// The first gesture's ways, then the second's, which wait until the first can no longer end.
    func _tapAlternatives(ending: @escaping (Value) -> Void) -> [_TapAlternative]? {
        guard let first = tapAlternatives(of: first, ending: { ending(.first($0)) }),
              let second = tapAlternatives(of: second, ending: { ending(.second($0)) }) else { return nil }
        return first + second
    }
}

extension SimultaneousGesture: _TapComposed {
    /// Ways of both gestures that end after as many taps end together, with both values. The others end alone.
    func _tapAlternatives(ending: @escaping (Value) -> Void) -> [_TapAlternative]? {
        var firstValue: First.Value?
        var secondValue: Second.Value?
        guard let first = tapAlternatives(of: first, ending: { firstValue = $0 }),
              let second = tapAlternatives(of: second, ending: { secondValue = $0 }) else { return nil }
        func finish() {
            let value = Value(first: firstValue, second: secondValue)
            firstValue = nil
            secondValue = nil
            ending(value)
        }
        var result: [_TapAlternative] = []
        var unmatched = second
        for one in first {
            if let index = unmatched.firstIndex(where: { $0.count == one.count }) {
                let other = unmatched.remove(at: index)
                result.append(_TapAlternative(count: one.count) { one.fire(); other.fire(); finish() })
            } else {
                result.append(_TapAlternative(count: one.count) { one.fire(); finish() })
            }
        }
        for other in unmatched {
            result.append(_TapAlternative(count: other.count) { other.fire(); finish() })
        }
        return result
    }
}
