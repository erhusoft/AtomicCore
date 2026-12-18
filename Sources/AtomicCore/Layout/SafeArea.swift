import AtomicGraph
import Foundation

/// The safe area while a node draws: `safe` is where content goes, `outer` how far a view at an edge of `safe` may
/// reach when it ignores the safe area. See docs/DISENO-AREA-SEGURA.md.
struct SafeAreaRegion: Sendable {
    var outer: LayoutRect
    var safe: LayoutRect

    /// `frame` grown, on `edges` where it lies on the edge of the safe area, out to the edge of the outer region.
    func reaching(from frame: LayoutRect, edges: Edge.Set) -> LayoutRect {
        func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.001 }
        var minX = frame.origin.x, minY = frame.origin.y
        var maxX = minX + frame.width, maxY = minY + frame.height
        if edges.contains(.leading), near(minX, safe.origin.x) { minX = outer.origin.x }
        if edges.contains(.top), near(minY, safe.origin.y) { minY = outer.origin.y }
        if edges.contains(.trailing), near(maxX, safe.origin.x + safe.width) { maxX = outer.origin.x + outer.width }
        if edges.contains(.bottom), near(maxY, safe.origin.y + safe.height) { maxY = outer.origin.y + outer.height }
        return LayoutRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}

/// Nodes that make and ignore safe area.
enum SafeArea {
    /// The safe area of the node being drawn, if a node around it made one. Task-local, so that hosts drawing on
    /// different threads do not see each other's.
    @TaskLocal static var region: SafeAreaRegion?

    /// Draws `child` in `frame` less `insets`, with `insets` added to the safe area.
    static func draw(_ child: LayoutEngineBox, in frame: LayoutRect, insets: LayoutInsets) -> [DisplayListItem] {
        let safe = LayoutRect(
            x: frame.origin.x + insets.leading, y: frame.origin.y + insets.top,
            width: max(0, frame.width - insets.horizontal), height: max(0, frame.height - insets.vertical))
        // Where this node sits on the edge of a safe area around it, what ignores the safe area reaches out to it.
        let outer = region?.reaching(from: frame, edges: .all) ?? frame
        return $region.withValue(SafeAreaRegion(outer: outer, safe: safe)) { child.items(in: safe) }
    }

    /// `child` padded by `insets` that count as safe area: sized like padding, and drawn inside the insets.
    static func padding(_ child: LayoutEngineBox, by insets: LayoutInsets) -> LayoutEngineBox {
        let padded = PaddingLayout.engine(child: child, insets: insets)
        return LayoutEngineBox(priority: child.priority, measure: { padded.size($0) }, draw: { frame in
            draw(child, in: frame, insets: insets)
        })
    }

    /// `child`, sized as it is, but drawn out into the safe area on `edges` where it lies on its edge.
    static func ignoring(_ child: LayoutEngineBox, edges: Edge.Set) -> LayoutEngineBox {
        child.redrawing { frame in
            child.items(in: region?.reaching(from: frame, edges: edges) ?? frame)
        }
    }
}

/// Puts a view at an edge of another and makes room for it there in the safe area (the modifier behind `safeAreaInset`).
public struct _SafeAreaInsetModifier<Content: View>: ViewModifier {
    public typealias Body = Never

    public var content: Content
    var edge: Edge
    /// Where the view goes along the edge: 0 at the start, 1 at the end.
    var placement: Double
    var spacing: Double?

    init(content: Content, edge: Edge, placement: Double, spacing: Double?) {
        self.content = content
        self.edge = edge
        self.placement = placement
        self.spacing = spacing
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let insetOutputs = Content._makeView(view: modifier[\.content], inputs: inputs.arranged(nil))
        outputs[PreferenceOutputKey.self] = combinePreferences([outputs, insetOutputs], in: inputs.owner)
        let insetLayout = insetOutputs[LayoutOutputKey.self]
        let value = modifier.value
        wrapNode(&outputs, owner: inputs.owner) { main in
            let inset = childEngine(insetLayout)
            let modifier = value.value
            let edge = modifier.edge, placement = modifier.placement, gap = modifier.spacing ?? 0
            let isVertical = edge == .top || edge == .bottom

            /// The inset's size for an edge of `length`, and the insets that leaves for the main view.
            func layout(along length: Double?) -> (LayoutSize, LayoutInsets) {
                let size = isVertical
                    ? inset.size(ProposedLayoutSize(width: length, height: nil))
                    : inset.size(ProposedLayoutSize(width: nil, height: length))
                let room = (isVertical ? size.height : size.width) + gap
                let insets = LayoutInsets(
                    top: edge == .top ? room : 0, leading: edge == .leading ? room : 0,
                    bottom: edge == .bottom ? room : 0, trailing: edge == .trailing ? room : 0)
                return (size, insets)
            }

            return LayoutEngineBox(priority: main.priority, measure: { proposal in
                let insets = layout(along: isVertical ? proposal.width : proposal.height).1
                return PaddingLayout.engine(child: main, insets: insets).size(proposal)
            }, draw: { frame in
                let (size, insets) = layout(along: isVertical ? frame.width : frame.height)
                let width = min(size.width, frame.width), height = min(size.height, frame.height)
                let place = LayoutRect(
                    x: edge == .leading ? frame.origin.x
                        : edge == .trailing ? frame.origin.x + frame.width - width
                        : frame.origin.x + (frame.width - width) * placement,
                    y: edge == .top ? frame.origin.y
                        : edge == .bottom ? frame.origin.y + frame.height - height
                        : frame.origin.y + (frame.height - height) * placement,
                    width: width, height: height)
                return SafeArea.draw(main, in: frame, insets: insets) + inset.items(in: place)
            })
        }
        return outputs
    }
}

extension View {
    /// Pads this view by `insets` of safe area: the content stays inside them, but a view at their edge that ignores
    /// the safe area reaches under them (`SwiftUI.View.safeAreaPadding(_:)`).
    nonisolated public func safeAreaPadding(_ insets: EdgeInsets) -> some View {
        modifier(SafeAreaPaddingModifier(insets: insets))
    }

    /// Pads `edges` of this view by `length` of safe area, 16 points by default
    /// (`SwiftUI.View.safeAreaPadding(_:_:)`).
    nonisolated public func safeAreaPadding(_ edges: Edge.Set = .all, _ length: Double? = nil) -> some View {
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
        edge: VerticalEdge, alignment: HorizontalAlignment = .center, spacing: Double? = nil,
        @ViewBuilder content: () -> V
    ) -> some View {
        modifier(_SafeAreaInsetModifier(
            content: content(), edge: edge == .top ? .top : .bottom,
            placement: Double(min(alignment.rawValue, 2)) / 2, spacing: spacing))
    }

    /// Puts `content` at the leading or trailing edge of this view, `spacing` away, and makes room for it there in
    /// the safe area (`SwiftUI.View.safeAreaInset(edge:alignment:spacing:content:)`).
    nonisolated public func safeAreaInset<V: View>(
        edge: HorizontalEdge, alignment: VerticalAlignment = .center, spacing: Double? = nil,
        @ViewBuilder content: () -> V
    ) -> some View {
        let placement = alignment == .top ? 0 : alignment == .bottom ? 1 : 0.5
        return modifier(_SafeAreaInsetModifier(
            content: content(), edge: edge == .leading ? .leading : .trailing, placement: placement,
            spacing: spacing))
    }
}
