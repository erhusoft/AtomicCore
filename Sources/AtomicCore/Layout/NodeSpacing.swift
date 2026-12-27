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
        /// The side of a spacer: that of any view, but a text beside it is not as far from others as from a text.
        case side
        /// Text, with what is beside it.
        case text(TextSpacing, beside: Beside)

        /// What there may be beside a text.
        enum Beside {
            /// No other kind of view.
            case nothing
            /// What asks for no space, and no other view.
            case spacer
            case view
        }

        /// The distance from the bottom of a node to the top of the next one.
        func distance(to below: Edge) -> Double {
            switch (self, below) {
            case (.none, _), (_, .none): 0
            case (.unset, _), (_, .unset), (.side, _), (_, .side): NodeSpacing.standard
            case (.standard, .standard): NodeSpacing.standard
            case let (.text(top, .nothing), .text(bottom, .nothing)): top.isSymbol ? 0 : bottom.leading
            case let (.text(_, .view), .text(bottom, .nothing)): bottom.above
            case (.text(_, .spacer), .text), (.text, .text(_, .spacer)): 0
            case let (.text(top, _), _): top.below
            case let (.standard, .text(bottom, _)): bottom.above
            }
        }

        /// The edge of nodes side by side.
        /// - Parameter inGrid: Whether they are cells of a grid, where one that asks for no space leaves the others
        ///   without what they do not ask for.
        static func union(_ edges: [Edge], inGrid: Bool = false) -> Edge {
            var text: TextSpacing?
            var hasView = false, hasSpacer = false, hasSide = false
            var isUnset = !edges.isEmpty
            for edge in edges {
                if case .unset = edge { continue }
                isUnset = false
                switch edge {
                case .unset: continue
                case .none: hasSpacer = true
                case .side: hasSide = true
                case .standard: hasView = true
                case let .text(own, beside):
                    text = text?.union(own) ?? own
                    switch beside {
                    case .nothing: break
                    case .spacer: hasSpacer = true
                    case .view: hasView = true
                    }
                }
            }
            if isUnset { return .unset }
            if let text { return .text(text, beside: hasView ? .view : hasSpacer || hasSide ? .spacer : .nothing) }
            if hasSide, !hasView { return .side }
            return hasSpacer && (inGrid || !hasView) ? .none : .standard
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
        let edge = Edge.text(spacing, beside: .nothing)
        return NodeSpacing(top: edge, bottom: edge)
    }

    /// The distance from this node to the next one along an axis.
    func distance(to next: NodeSpacing, horizontal: Bool) -> Double {
        guard horizontal else { return bottom.distance(to: next.top) }
        return trailing == 0 || next.leading == 0 ? 0 : max(trailing, next.leading)
    }

    /// The spacing of a line of nodes.
    static func line(_ nodes: [LayoutEngineBox], horizontal: Bool, inGrid: Bool = false) -> NodeSpacing {
        guard let first = nodes.first, let last = nodes.last else { return .zero }
        guard horizontal else {
            // Its sides are those of what is in it: none only where none of them asks for any [O: AtomicUI/Probes,
            // `random-layout`].
            func side(_ all: [Double]) -> Double { all.contains { $0 != 0 } ? all.max() ?? standard : 0 }
            return NodeSpacing(top: first.spacing.top, bottom: last.spacing.bottom,
                               leading: side(nodes.map(\.spacing.leading)), trailing: side(nodes.map(\.spacing.trailing)))
        }
        let all = nodes.map(\.spacing)
        return NodeSpacing(top: .union(all.map(\.top), inGrid: inGrid), bottom: .union(all.map(\.bottom), inGrid: inGrid),
                           leading: first.spacing.leading, trailing: last.spacing.trailing)
    }

    /// The spacing of nodes one on top of another.
    static func layers(_ nodes: [LayoutEngineBox]) -> NodeSpacing {
        guard !nodes.isEmpty else { return .zero }
        let all = nodes.map(\.spacing)
        return NodeSpacing(top: .union(all.map(\.top)), bottom: .union(all.map(\.bottom)),
                           leading: all.map(\.leading).max() ?? standard, trailing: all.map(\.trailing).max() ?? standard)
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
@_spi(Host) public struct _StandardSpacingModifier: _RemoveGlobalActorIsolation, ViewModifier {
    @_spi(Host) public typealias Body = Never
    var isOn = true

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let source = modifier.value
        wrapNode(&outputs, in: inputs) { child in
            guard source.value.isOn else { return child }
            let node = LayoutEngineBox(priority: child.priority, measure: { child.size($0) }, draw: { child.items(in: $0) })
            node.contentHitShapes = child.contentHitShapes
            node.spacingSource = .standard
            return node
        }
        return outputs
    }
}

/// Makes a view, without size, of what holds none, as the label of a control is.
@_spi(Host) public struct _StandInModifier: _RemoveGlobalActorIsolation, ViewModifier {
    @_spi(Host) public typealias Body = Never

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        wrapNode(&outputs, owner: inputs.owner) { child in
            guard child.isNothing else { return child }
            let node = LayoutEngineBox(measure: { _ in .zero }, draw: { child.items(in: $0) })
            node.spacingSource = .standard
            return node
        }
        return outputs
    }
}

nonisolated extension View {
    /// This view or, if it stands for none, one without size.
    @_spi(Host) nonisolated public func _orStandIn() -> some View { modifier(_StandInModifier()) }

    /// This view at the standard distance from its neighbours in a stack with no spacing of its own.
    @_spi(Host) public func _standardSpacing(_ isOn: Bool = true) -> some View {
        modifier(_StandardSpacingModifier(isOn: isOn))
    }
}
