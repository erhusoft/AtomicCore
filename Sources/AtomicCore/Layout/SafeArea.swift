import AtomicGraph
import Foundation

/// The safe area while a node draws: `safe` is where content goes, `outer` how far a view at an edge of `safe` may
/// reach when it ignores the safe area. See docs/DISENO-AREA-SEGURA.md.
struct SafeAreaRegion: Equatable, Sendable {
    var outer: LayoutRect
    var safe: LayoutRect

    /// How much of what is not safe there is at each side of `frame`, where it lies on the edge of the safe area or
    /// goes past it.
    func insets(of frame: LayoutRect) -> LayoutInsets {
        func room(_ isAtEdge: Bool, _ room: Double) -> Double { isAtEdge && room > 0 ? room : 0 }
        // Where nothing was taken from an edge, what goes past it is only larger than what it is in.
        return LayoutInsets(
            top: room(safe.minY > outer.minY && frame.minY < safe.minY + 0.001, frame.minY - outer.minY),
            leading: room(safe.minX > outer.minX && frame.minX < safe.minX + 0.001, frame.minX - outer.minX),
            bottom: room(safe.maxY < outer.maxY && frame.maxY > safe.maxY - 0.001, outer.maxY - frame.maxY),
            trailing: room(safe.maxX < outer.maxX && frame.maxX > safe.maxX - 0.001, outer.maxX - frame.maxX))
    }

    /// `frame` grown, on `edges` where it lies on the edge of the safe area, out to the edge of the outer region.
    func reaching(from frame: LayoutRect, edges: Edge.Set) -> LayoutRect {
        let insets = insets(of: frame)
        let top = edges.contains(.top) ? insets.top : 0, leading = edges.contains(.leading) ? insets.leading : 0
        let bottom = edges.contains(.bottom) ? insets.bottom : 0, trailing = edges.contains(.trailing) ? insets.trailing : 0
        return LayoutRect(x: frame.minX - leading, y: frame.minY - top,
                          width: frame.width + leading + trailing, height: frame.height + top + bottom)
    }

    /// The region for what moves along some axes, which has no safe area along them, or `nil` when none is left.
    func moving(horizontally: Bool, vertically: Bool) -> SafeAreaRegion? {
        if horizontally && vertically { return nil }
        var region = self
        if horizontally {
            region.outer.origin.x = safe.minX
            region.outer.size.width = safe.width
        }
        if vertically {
            region.outer.origin.y = safe.minY
            region.outer.size.height = safe.height
        }
        return region
    }
}

/// Nodes that make and ignore safe area.
enum SafeArea {
    /// The safe area of the node being drawn, if a node around it made one. Task-local, so that hosts drawing on
    /// different threads do not see each other's.
    @TaskLocal static var region: SafeAreaRegion?

    /// Draws `child` in `frame` less `insets`, or in `place` inside that, with `insets` added to the safe area.
    static func draw(
        _ child: LayoutEngineBox, in frame: LayoutRect, insets: LayoutInsets, at place: LayoutRect? = nil
    ) -> [DisplayListItem] {
        LayoutEngineBox.markDependsOnOrigin()
        let safe = LayoutRect(
            x: frame.origin.x + insets.leading, y: frame.origin.y + insets.top,
            width: max(0, frame.width - insets.horizontal), height: max(0, frame.height - insets.vertical))
        // Where this node sits on the edge of a safe area around it, what ignores the safe area reaches out to it.
        let outer = region?.reaching(from: frame, edges: .all) ?? frame
        return $region.withValue(SafeAreaRegion(outer: outer, safe: safe)) { child.items(in: place ?? safe) }
    }

    /// `child` padded by `insets` that count as safe area: sized like padding, and drawn inside the insets.
    static func padding(_ child: LayoutEngineBox, by insets: LayoutInsets) -> LayoutEngineBox {
        let padded = PaddingLayout.engine(child: child, insets: insets)
        let node = LayoutEngineBox(measure: { padded.size($0) }, draw: { frame in
            draw(child, in: frame, insets: insets)
        })
        node.spacingSource = .node(child, keeping: PaddingLayout.untouched(by: insets))
        return node
    }

    /// `child`, sized as it is, but drawn out into the safe area on `edges` where it lies on its edge.
    static func ignoring(_ child: LayoutEngineBox, edges: Edge.Set) -> LayoutEngineBox {
        let node = LayoutEngineBox(measure: { child.size($0) }, draw: { frame in
            if region != nil { LayoutEngineBox.markDependsOnOrigin() }
            return child.items(in: region?.reaching(from: frame, edges: edges) ?? frame)
        })
        node.contentHitShapes = child.contentHitShapes
        node.spacingSource = .standard
        return node
    }
}

/// Puts a view at an edge of another and makes room for it there in the safe area (the modifier behind `safeAreaInset`).
public struct _SafeAreaInsetModifier<Content: View>: _RemoveGlobalActorIsolation, ViewModifier {
    public typealias Body = Never

    public var content: Content
    var edge: Edge
    /// The guide that lines the view up with the one it is put at the edge of.
    var guide: GuideKey
    var spacing: CGFloat?

    init(content: Content, edge: Edge, guide: GuideKey, spacing: CGFloat?) {
        self.content = content
        self.edge = edge
        self.guide = guide
        self.spacing = spacing
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let insetOutputs = inputs.layered(modifier[\.content])
        outputs[PreferenceOutputKey.self] = combinePreferences([outputs, insetOutputs], in: inputs.owner)
        let insetLayout = insetOutputs[LayoutOutputKey.self]
        let value = modifier.value
        wrapNode(&outputs, in: inputs) { main in
            let inset = childEngine(insetLayout)
            let modifier = value.value
            let edge = modifier.edge, isVertical = edge == .top || edge == .bottom, isFirst = edge == .top || edge == .leading
            // The two share the room as in a stack where the inset is served first. They are as far apart as they would
            // be with the inset last, whatever its edge.
            let gap = modifier.spacing.map { Double($0) } ?? main.spacing.distance(to: inset.spacing, horizontal: !isVertical)
            let parts = [PrioritizedChild(engine: main, priority: 0), PrioritizedChild(engine: inset, priority: 1)]
            func sizes(_ proposal: ProposedLayoutSize) -> (main: LayoutSize, inset: LayoutSize) {
                let resolved = PrioritizedStack.resolve(children: parts, spacing: gap, proposal: proposal,
                                                        axis: isVertical ? .vertical : .horizontal)
                let sizes = zip(resolved.widths, resolved.heights).map { length, breadth in
                    isVertical ? LayoutSize(width: breadth, height: length) : LayoutSize(width: length, height: breadth)
                }
                return (sizes[0], sizes[1])
            }
            /// Where the two go in `frame`: the main view in the middle across it, and the inset lined up with it.
            func place(_ frame: LayoutRect, _ proposal: ProposedLayoutSize) -> (main: LayoutRect, inset: LayoutRect) {
                let (mainSize, insetSize) = sizes(isVertical
                    ? ProposedLayoutSize(width: proposal.width ?? frame.width, height: proposal.height)
                    : ProposedLayoutSize(width: proposal.width, height: proposal.height ?? frame.height))
                var mainRect = LayoutRect(origin: frame.origin, size: mainSize)
                var insetRect = LayoutRect(origin: frame.origin, size: insetSize)
                let guide = modifier.guide
                let shift = main.dimensions(mainSize)[guide] - inset.dimensions(insetSize)[guide]
                if isVertical {
                    mainRect.origin.x += (frame.width - mainSize.width) / 2
                    insetRect.origin.x = mainRect.origin.x + shift
                    if isFirst { mainRect.origin.y += insetSize.height + gap } else { insetRect.origin.y += mainSize.height + gap }
                } else {
                    mainRect.origin.y += (frame.height - mainSize.height) / 2
                    insetRect.origin.y = mainRect.origin.y + shift
                    if isFirst { mainRect.origin.x += insetSize.width + gap } else { insetRect.origin.x += mainSize.width + gap }
                }
                return (mainRect, insetRect)
            }

            let node = LayoutEngineBox(measure: { proposal in
                let (main, inset) = sizes(proposal)
                return isVertical
                    ? LayoutSize(width: max(main.width, inset.width), height: main.height + gap + inset.height)
                    : LayoutSize(width: main.width + gap + inset.width, height: max(main.height, inset.height))
            }, place: { frame, proposal in
                let (mainRect, insetRect) = place(frame, proposal)
                let room = (isVertical ? insetRect.height : insetRect.width) + gap
                let insets = LayoutInsets(
                    top: edge == .top ? room : 0, leading: edge == .leading ? room : 0,
                    bottom: edge == .bottom ? room : 0, trailing: edge == .trailing ? room : 0)
                return SafeArea.draw(main, in: frame, insets: insets, at: mainRect) + inset.items(in: insetRect)
            })
            node.forwardGuides(of: main) { [weak node] in
                place(LayoutRect(size: $0), node?.proposal(for: $0) ?? ProposedLayoutSize($0)).main
            }
            node.spacingSource = .standard
            return node
        }
        return outputs
    }
}

nonisolated extension View {
    /// Pads this view by `insets` of safe area: the content stays inside them, but a view at their edge that ignores
    /// the safe area reaches under them (`SwiftUI.View.safeAreaPadding(_:)`).
    nonisolated public func safeAreaPadding(_ insets: EdgeInsets) -> some View {
        modifier(SafeAreaPaddingModifier(insets: insets))
    }

    /// Pads `edges` of this view by `length` of safe area, 16 points by default
    /// (`SwiftUI.View.safeAreaPadding(_:_:)`).
    nonisolated public func safeAreaPadding(_ edges: Edge.Set = .all, _ length: CGFloat? = nil) -> some View {
        let length = length ?? 16
        return safeAreaPadding(EdgeInsets(
            top: edges.contains(.top) ? length : 0, leading: edges.contains(.leading) ? length : 0,
            bottom: edges.contains(.bottom) ? length : 0, trailing: edges.contains(.trailing) ? length : 0))
    }

    /// Pads every edge of this view by `length` of safe area (`SwiftUI.View.safeAreaPadding(_:)`).
    nonisolated public func safeAreaPadding(_ length: Double) -> some View {
        safeAreaPadding(.all, length)
    }

    /// Lets this view reach out into the safe area on `edges` where it lies on its edge, without changing its size
    /// (`SwiftUI.View.ignoresSafeArea(_:edges:)`).
    nonisolated public func ignoresSafeArea(_ regions: SafeAreaRegions = .all, edges: Edge.Set = .all) -> some View {
        modifier(_SafeAreaRegionsIgnoringLayout(regions: regions, edges: edges))
    }

    /// Lets this view reach out into the safe area on `edges` (`SwiftUI.View.edgesIgnoringSafeArea(_:)`).
    nonisolated public func edgesIgnoringSafeArea(_ edges: Edge.Set) -> some View {
        modifier(_SafeAreaIgnoringLayout(edges: edges))
    }

    /// Puts `content` at the top or bottom edge of this view, `spacing` away, and makes room for it there in the
    /// safe area (`SwiftUI.View.safeAreaInset(edge:alignment:spacing:content:)`).
    nonisolated public func safeAreaInset<V: View>(
        edge: VerticalEdge, alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil,
        @ViewBuilder content: () -> V
    ) -> some View {
        modifier(_SafeAreaInsetModifier(
            content: content(), edge: edge == .top ? .top : .bottom, guide: alignment.guide, spacing: spacing))
    }

    /// Puts `content` at the leading or trailing edge of this view, `spacing` away, and makes room for it there in
    /// the safe area (`SwiftUI.View.safeAreaInset(edge:alignment:spacing:content:)`).
    nonisolated public func safeAreaInset<V: View>(
        edge: HorizontalEdge, alignment: VerticalAlignment = .center, spacing: CGFloat? = nil,
        @ViewBuilder content: () -> V
    ) -> some View {
        modifier(_SafeAreaInsetModifier(
            content: content(), edge: edge == .leading ? .leading : .trailing, guide: alignment.guide,
            spacing: spacing))
    }
}
