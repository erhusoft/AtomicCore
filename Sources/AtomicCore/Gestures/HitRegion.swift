import AtomicGraph

/// An area of the drawing that answers to the pointer. It travels in the display list, so it is laid out, moved and
/// removed together with what is seen.
public final class HitRegion: Equatable, @unchecked Sendable {
    /// What has to happen over the region for its action to run.
    public enum Kind: Equatable, Sendable {
        /// Press and release inside, however long it takes, as a button does.
        case press
        /// This many quick taps.
        case tap(count: Int)
    }

    /// Identifies the view that owns the region across renders.
    public let id: UInt64
    public let kind: Kind
    let action: () -> Void

    init(id: UInt64, kind: Kind, action: @escaping () -> Void) {
        self.id = id
        self.kind = kind
        self.action = action
    }

    public static func == (lhs: HitRegion, rhs: HitRegion) -> Bool {
        lhs === rhs
    }
}

/// Gives a view a hit region the size of its frame. It goes behind the view's own items, so that the regions of the
/// views inside are found first.
func addHitRegion<Value>(
    _ outputs: inout ViewOutputs,
    owner: Subgraph,
    source: Attribute<Value>,
    region: @escaping (Value) -> (kind: HitRegion.Kind, action: () -> Void)?
) {
    wrapNode(&outputs, owner: owner) { child in
        let identity = UInt32(truncatingIfNeeded: source.id.rawValue)
        guard let found = region(source.value) else { return child.redrawing { child.items(in: $0) } }
        let hit = HitRegion(id: UInt64(source.id.rawValue), kind: found.kind, action: found.action)
        return child.redrawing { frame in
            [DisplayListItem(
                frame: frame.origin,
                size: frame.size,
                version: DisplayVersion(value: 1),
                identity: identity,
                payload: 4,
                content: .hitRegion(hit)
            )] + child.items(in: frame)
        }
    }
}

/// The modifier with which controls mark the area that activates them.
public struct _PressModifier: ViewModifier {
    public var action: () -> Void

    public init(action: @escaping () -> Void) {
        self.action = action
    }

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_PressModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        addHitRegion(&outputs, owner: inputs.owner, source: modifier.value) { (.press, $0.action) }
        return outputs
    }
}

extension View {
    /// Runs `action` when the pointer is pressed and released on this view. Controls are built on it.
    nonisolated public func _onPress(perform action: @escaping () -> Void) -> ModifiedContent<Self, _PressModifier> {
        modifier(_PressModifier(action: action))
    }
}
