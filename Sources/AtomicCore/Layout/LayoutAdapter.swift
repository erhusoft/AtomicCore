/// Makes the layout nodes of a `Layout`: the stack layouts use the stacks' own arrangements, and any other layout
/// measures and places its subviews itself.
final class LayoutAdapter {
    private let layout: () -> any Layout
    /// Whether rows go from the trailing side, as in a right-to-left layout.
    private let mirrored: () -> Bool

    init(mirrored: @escaping () -> Bool = { false }, _ layout: @escaping () -> any Layout) {
        self.layout = layout
        self.mirrored = mirrored
    }

    /// The axis the layout lines its subviews up along, if it is a stack that does.
    var axis: Axis? {
        switch Self.arrangement(of: layout()) {
        case .row?: .horizontal
        case .column?: .vertical
        default: nil
        }
    }

    /// A node that arranges `children` with the current layout.
    func engine(children: [LayoutEngineBox]) -> LayoutEngineBox {
        let node: LayoutEngineBox
        if let arrangement = Self.arrangement(of: layout(), mirrored: mirrored) {
            node = StackNode.engine(children: children, arrangement: arrangement)
        } else {
            let all = children.flatMap { $0.arrangedBy === self ? $0.arrangedChildren ?? [$0] : [$0] }
                .filter(StackNode.isPresent)
            node = Self.custom(layout(), children: all)
            node.arrangedChildren = all
        }
        node.arrangedBy = self
        return node
    }

    /// The stack arrangement a built-in layout stands for, or `nil` for any other layout.
    private static func arrangement(of layout: any Layout, mirrored: @escaping () -> Bool = { false })
        -> StackArrangement? {
        switch layout {
        case let any as AnyLayout: return arrangement(of: any.base, mirrored: mirrored)
        case let stack as HStackLayout:
            return .row(spacing: { stack.spacing.map { Double($0) } }, alignment: { stack.alignment }, mirrored: mirrored)
        case let stack as _HStackLayout:
            return .row(spacing: { stack.spacing.map { Double($0) } }, alignment: { stack.alignment }, mirrored: mirrored)
        case let stack as VStackLayout:
            return .column(spacing: { stack.spacing.map { Double($0) } }, alignment: { stack.alignment })
        case let stack as _VStackLayout:
            return .column(spacing: { stack.spacing.map { Double($0) } }, alignment: { stack.alignment })
        case let stack as ZStackLayout: return .layers(alignment: { stack.alignment })
        case let stack as _ZStackLayout: return .layers(alignment: { stack.alignment })
        default: return nil
        }
    }

    /// A node whose layout measures and places `children` itself. A child the layout does not place is drawn in the
    /// middle of the container at its ideal size.
    private static func custom<L: Layout>(_ layout: L, children: [LayoutEngineBox]) -> LayoutEngineBox {
        func subviews(_ placements: LayoutPlacements?) -> LayoutSubviews {
            LayoutSubviews(subviews: children.enumerated().map {
                LayoutSubview(engine: $0.element, index: $0.offset, placements: placements)
            })
        }
        let node = LayoutEngineBox(measure: { proposal in
            let measured = subviews(nil)
            var cache = layout.makeCache(subviews: measured)
            return layout.sizeThatFits(proposal: proposal, subviews: measured, cache: &cache)
        }, draw: { frame in
            let placements = LayoutPlacements()
            let placing = subviews(placements)
            var cache = layout.makeCache(subviews: placing)
            layout.placeSubviews(in: frame, proposal: ProposedLayoutSize(width: frame.width, height: frame.height),
                                 subviews: placing, cache: &cache)
            return StackNode.inDrawingOrder(children.enumerated().map { index, child in
                let rect = placements.rects[index] ?? {
                    let size = child.size(.unspecified)
                    return LayoutRect(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2,
                                      width: size.width, height: size.height)
                }()
                return (child, child.items(in: rect))
            })
        })
        node.mergedGuides = { key, size in
            let bounds = LayoutRect(size: size), proposal = ProposedLayoutSize(width: size.width, height: size.height)
            let placements = LayoutPlacements()
            let placing = subviews(placements)
            var cache = layout.makeCache(subviews: placing)
            // The layout says where the guide is, or it is where the guides of what it places are.
            let own = key.isHorizontal
                ? layout.explicitAlignment(of: HorizontalAlignment(rawValue: key.rawValue), in: bounds,
                                           proposal: proposal, subviews: placing, cache: &cache)
                : layout.explicitAlignment(of: VerticalAlignment(rawValue: key.rawValue), in: bounds,
                                           proposal: proposal, subviews: placing, cache: &cache)
            if let own { return own }
            layout.placeSubviews(in: bounds, proposal: proposal, subviews: placing, cache: &cache)
            let placed = children.indices.filter { placements.rects[$0] != nil }
            return LayoutEngineBox.merged(key, of: placed.map { children[$0] }, in: placed.map { placements.rects[$0]! })
        }
        return node
    }
}
