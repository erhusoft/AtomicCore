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
            let layout = layout()
            let base: any Layout = (layout as? AnyLayout)?.base ?? layout
            node = custom(base, children: all)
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
            return .row(spacing: { stack.spacing }, alignment: { stack.alignment }, mirrored: mirrored)
        case let stack as _HStackLayout:
            return .row(spacing: { stack.spacing }, alignment: { stack.alignment }, mirrored: mirrored)
        case let stack as VStackLayout:
            return .column(spacing: { stack.spacing }, alignment: { stack.alignment })
        case let stack as _VStackLayout:
            return .column(spacing: { stack.spacing }, alignment: { stack.alignment })
        case let stack as ZStackLayout: return .layers(alignment: { stack.alignment })
        case let stack as _ZStackLayout: return .layers(alignment: { stack.alignment })
        case let grid as GridLayout:
            return .grid(spacing: { grid.verticalSpacing }, columnSpacing: { Double(grid.horizontalSpacing ?? 8) },
                         alignment: { grid.alignment })
        default: return nil
        }
    }

    /// The cache of a custom layout, with the node it was last brought up to date for.
    private final class KeptCache<L: Layout> {
        var cache: L.Cache
        var node: AnyObject

        init(cache: L.Cache, node: AnyObject) {
            self.cache = cache
            self.node = node
        }
    }
    /// Tells a node of the container from the ones before it.
    private final class Version {}
    /// The cache lasts as long as the container, and is updated when the layout or its views change.
    private var kept: AnyObject?

    /// A node whose layout measures and places `children` itself. A child the layout does not place is drawn in the
    /// middle of the container at its ideal size.
    private func custom<L: Layout>(_ layout: L, children: [LayoutEngineBox]) -> LayoutEngineBox {
        let direction = mirrored() ? LayoutDirection.rightToLeft : .leftToRight
        func subviews(_ placements: LayoutPlacements?) -> LayoutSubviews {
            LayoutSubviews(subviews: children.enumerated().map {
                LayoutSubview(engine: $0.element, index: $0.offset, placements: placements)
            }, layoutDirection: direction)
        }
        let measured = subviews(nil)
        let version = Version()
        func cache() -> KeptCache<L> {
            guard let kept = self.kept as? KeptCache<L> else {
                let made = KeptCache<L>(cache: layout.makeCache(subviews: measured), node: version)
                self.kept = made
                return made
            }
            if kept.node !== version {
                kept.node = version
                layout.updateCache(&kept.cache, subviews: measured)
            }
            return kept
        }
        /// Where the layout puts each child, or `nil`. It places from left to right, and the container turns it around.
        func place(in frame: LayoutRect, _ proposal: ProposedLayoutSize) -> [LayoutRect?] {
            let placements = LayoutPlacements()
            layout.placeSubviews(in: frame, proposal: proposal, subviews: subviews(placements), cache: &cache().cache)
            return children.indices.map { index in
                guard var rect = placements.rects[index] else { return nil }
                if direction == .rightToLeft { rect.origin.x = frame.minX + frame.maxX - rect.maxX }
                return rect
            }
        }
        let node = LayoutEngineBox(measure: { proposal in
            layout.sizeThatFits(proposal: proposal, subviews: measured, cache: &cache().cache)
        }, place: { frame, proposal in
            let rects = place(in: frame, proposal)
            return StackNode.inDrawingOrder(zip(children, rects).map { child, rect in
                (child, child.items(in: rect ?? {
                    let size = child.size(.unspecified)
                    return LayoutRect(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2,
                                      width: size.width, height: size.height)
                }()))
            })
        })
        node.spacingSource = .made { layout.spacing(subviews: measured, cache: &cache().cache).node }
        node.mergedGuides = { [weak node] key, size in
            let bounds = LayoutRect(size: size), proposal = node?.proposal(for: size) ?? ProposedLayoutSize(size)
            // The layout says where the guide is, or it is where the guides of what it places are.
            let own = key.isHorizontal
                ? layout.explicitAlignment(of: HorizontalAlignment(rawValue: key.rawValue), in: bounds,
                                           proposal: proposal, subviews: measured, cache: &cache().cache)
                : layout.explicitAlignment(of: VerticalAlignment(rawValue: key.rawValue), in: bounds,
                                           proposal: proposal, subviews: measured, cache: &cache().cache)
            if let own { return own }
            let placed = zip(children, place(in: bounds, proposal)).filter { $0.1 != nil }
            return LayoutEngineBox.merged(key, of: placed.map(\.0), in: placed.map { $0.1! })
        }
        return node
    }
}
