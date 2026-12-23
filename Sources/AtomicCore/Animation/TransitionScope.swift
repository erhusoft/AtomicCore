import AtomicGraph

/// The transition of a view, travelling in the display list around what it draws.
public final class TransitionScope: Equatable, @unchecked Sendable {
    /// Created once per view, so that it tells one view from another across renders.
    final class Identity {}

    let identity: Identity
    let transition: AnyTransition

    init(identity: Identity, transition: AnyTransition) {
        self.identity = identity
        self.transition = transition
    }

    public static func == (lhs: TransitionScope, rhs: TransitionScope) -> Bool {
        lhs === rhs
    }
}

extension _TransitionModifier {
    nonisolated public static func _makeView(
        modifier: _GraphValue<_TransitionModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let attribute = modifier.value
        let identity = TransitionScope.Identity()
        let branch = inputs.branch
        wrapNode(&outputs, owner: inputs.owner) { child in
            branch?.goesFirst = attribute.value.transition.effect == .identity
            let scope = TransitionScope(identity: identity, transition: attribute.value.transition)
            return child.surrounded(identity: displayIdentity(attribute.id)) { (.beginTransition(scope), $0) }
        }
        return outputs
    }
}

/// What a transition does to a view in one direction, arriving or leaving.
struct TransitionPlan {
    /// Its opacity while absent.
    var opacity = 1.0
    /// How far it is from its place while absent, in points.
    var offsetX = 0.0
    var offsetY = 0.0
    /// How blurred it is while absent.
    var blur = 0.0
    /// How far the view is from its place while absent, in widths and heights of its own.
    var shiftX = 0.0
    var shiftY = 0.0
    /// Its scale while absent.
    var scale = 1.0
    /// The animation the transition brings with it.
    var animation: Animation?

    init(_ transition: AnyTransition, arriving: Bool) {
        // Combined transitions form a tree, walked without recursion.
        var pending = [transition]
        while let next = pending.popLast() {
            switch next.effect {
            case .identity:
                break
            case .opacity:
                opacity = 0
            case .move(let edge):
                switch edge {
                case .top: shiftY -= 1
                case .bottom: shiftY += 1
                case .leading: shiftX -= 1
                case .trailing: shiftX += 1
                }
            case .scale(let value):
                scale *= value
            case .slide:
                shiftX += arriving ? -1 : 1
            case let .asymmetric(insertion, removal):
                pending.append(arriving ? insertion : removal)
            case let .combined(first, second):
                pending.append(first)
                pending.append(second)
            case let .animated(inner, own):
                animation = own
                pending.append(inner)
            case .custom(let custom):
                merge(custom.absentEffects(arriving: arriving))
            }
        }
    }

    /// Whether the view looks any different on its way.
    var changesAnything: Bool {
        opacity != 1 || shiftX != 0 || shiftY != 0 || offsetX != 0 || offsetY != 0 || scale != 1 || blur != 0
    }

    init() {}

    /// Adds what `other` does to what this plan does.
    mutating func merge(_ other: TransitionPlan) {
        opacity *= other.opacity
        shiftX += other.shiftX
        shiftY += other.shiftY
        offsetX += other.offsetX
        offsetY += other.offsetY
        scale *= other.scale
        blur += other.blur
        if let own = other.animation { animation = own }
    }

    /// The items of `groups` as they look when the view is `presence` there, from 0 (absent) to 1. The view takes up
    /// `bounds`.
    func apply(_ presence: Double, to groups: inout [[DisplayListItem]], in range: ClosedRange<Int>, bounds: DisplayListItem) {
        let absent = 1 - presence
        let dx = (shiftX * bounds.size.width + offsetX) * absent
        let dy = (shiftY * bounds.size.height + offsetY) * absent
        for index in range {
            for position in groups[index].indices {
                groups[index][position].frame.x += dx
                groups[index][position].frame.y += dy
            }
        }
        var frame = bounds
        frame.frame.x += dx
        frame.frame.y += dy
        var effects: [DisplayListContent] = []
        if opacity != 1 { effects.append(.beginOpacity(opacity + (1 - opacity) * presence)) }
        if scale != 1 { effects.append(.beginScale(scale + (1 - scale) * presence)) }
        if blur != 0 { effects.append(.beginBlur(radius: blur * absent, isOpaque: false)) }
        for effect in effects {
            var begin = frame
            begin.content = effect
            var end = frame
            end.content = .endEffect
            // Inside the markers of the transition itself.
            groups[range.lowerBound].append(begin)
            groups[range.upperBound].insert(end, at: 0)
        }
    }
}
