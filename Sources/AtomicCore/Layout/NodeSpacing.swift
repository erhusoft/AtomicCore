import AtomicGraph

/// The space a text wants around it, which depends on its font.
public struct TextSpacing: Equatable, Sendable {
    /// To a view that is not text, above the text.
    public var above: Double
    /// To a view that is not text, below the text.
    public var below: Double
    /// To another text above it.
    public var leading: Double
    /// Whether it is a symbol, that leaves no space to a text under it.
    public var isSymbol: Bool

    public init(above: Double, below: Double, leading: Double = 0, isSymbol: Bool = false) {
        self.above = above
        self.below = below
        self.leading = leading
        self.isSymbol = isSymbol
    }

    func union(_ other: TextSpacing) -> TextSpacing {
        TextSpacing(above: max(above, other.above), below: max(below, other.below),
                    leading: max(leading, other.leading), isSymbol: isSymbol && other.isSymbol)
    }
}

/// The space a node wants to its neighbours in a stack that sets none.
struct NodeSpacing {
    /// The distance between two views that ask for nothing else.
    static let standard = 8.0

    /// What a node has at its top or bottom.
    enum Edge {
        /// Any view.
        case standard
        /// Nothing said yet: the standard distance, or that of what it is put together with.
        case unset
        /// No space, such as a spacer or an empty text.
        case none
        /// Text, `isAlone` when no other kind of view is beside it.
        case text(TextSpacing, isAlone: Bool)

        /// The distance from the bottom of a node to the top of the next one.
        func distance(to below: Edge) -> Double {
            switch (self, below) {
            case (.none, _), (_, .none): 0
            case (.unset, _), (_, .unset): NodeSpacing.standard
            case (.standard, .standard): NodeSpacing.standard
            case let (.text(top, true), .text(bottom, true)): top.isSymbol ? 0 : bottom.leading
            case let (.text(_, false), .text(bottom, true)): bottom.above
            case let (.text(top, _), _): top.below
            case let (.standard, .text(bottom, _)): bottom.above
            }
        }

        /// The edge of nodes side by side.
        static func union(_ edges: [Edge]) -> Edge {
            var text: TextSpacing?
            var isAlone = true
            var isEmpty = true
            var isUnset = !edges.isEmpty
            for edge in edges {
                if case .unset = edge { continue }
                isUnset = false
                switch edge {
                case .none, .unset: continue
                case .standard: isAlone = false
                case let .text(own, alone):
                    text = text?.union(own) ?? own
                    if !alone { isAlone = false }
                }
                isEmpty = false
            }
            if isUnset { return .unset }
            if let text { return .text(text, isAlone: isAlone) }
            return isEmpty && !edges.isEmpty ? .none : .standard
        }
    }

    var top = Edge.standard
    var bottom = Edge.standard
    var leading = standard
    var trailing = standard

    /// That of a spacer.
    static let zero = NodeSpacing(top: .none, bottom: .none, leading: 0, trailing: 0)

    /// Whether it is that of a spacer, along the axis of its stack or both.
    var isOfSpacer: Bool {
        if case .none = top, case .none = bottom { return true }
        return leading == 0 && trailing == 0
    }

    static func text(_ spacing: TextSpacing?) -> NodeSpacing {
        guard let spacing else { return NodeSpacing() }
        let edge = Edge.text(spacing, isAlone: true)
        return NodeSpacing(top: edge, bottom: edge)
    }

    /// The distance from this node to the next one along an axis.
    func distance(to next: NodeSpacing, horizontal: Bool) -> Double {
        guard horizontal else { return bottom.distance(to: next.top) }
        return trailing == 0 || next.leading == 0 ? 0 : max(trailing, next.leading)
    }

    /// The spacing of a line of nodes.
    static func line(_ nodes: [LayoutEngineBox], horizontal: Bool) -> NodeSpacing {
        guard let first = nodes.first, let last = nodes.last else { return NodeSpacing() }
        guard horizontal else { return NodeSpacing(top: first.spacing.top, bottom: last.spacing.bottom) }
        let all = nodes.map(\.spacing)
        return NodeSpacing(top: .union(all.map(\.top)), bottom: .union(all.map(\.bottom)),
                           leading: first.spacing.leading, trailing: last.spacing.trailing)
    }

    /// The spacing of nodes one on top of another.
    static func layers(_ nodes: [LayoutEngineBox]) -> NodeSpacing {
        let all = nodes.map(\.spacing)
        return NodeSpacing(top: .union(all.map(\.top)), bottom: .union(all.map(\.bottom)))
    }

    /// The part of this spacing that is still there after a change to the edges not in `edges`.
    func keeping(_ edges: AtomicCore.Edge.Set) -> NodeSpacing {
        var kept = NodeSpacing()
        if edges.contains(.top) { kept.top = top }
        if edges.contains(.bottom) { kept.bottom = bottom }
        if edges.contains(.leading) { kept.leading = leading }
        if edges.contains(.trailing) { kept.trailing = trailing }
        return kept
    }
}

/// Where a node gets its spacing from. It is worked out only when a stack asks for it.
enum NodeSpacingSource {
    /// Nothing said: the standard one, or that of the node it is built around.
    case unset
    case standard
    case node(LayoutEngineBox, keeping: AtomicCore.Edge.Set)
    case made(() -> NodeSpacing)
}

/// Makes a view keep the standard distance to its neighbours, as controls do whatever they are made of.
@_spi(Host) public struct _StandardSpacingModifier: ViewModifier {
    @_spi(Host) public typealias Body = Never
    var isOn = true

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let source = modifier.value
        wrapNode(&outputs, owner: inputs.owner) { child in
            guard source.value.isOn else { return child }
            let node = LayoutEngineBox(priority: child.priority, measure: { child.size($0) }, draw: { child.items(in: $0) })
            node.contentHitShapes = child.contentHitShapes
            node.spacingSource = .standard
            return node
        }
        return outputs
    }
}

extension View {
    /// This view at the standard distance from its neighbours in a stack with no spacing of its own.
    @_spi(Host) public func _standardSpacing(_ isOn: Bool = true) -> some View {
        modifier(_StandardSpacingModifier(isOn: isOn))
    }
}
