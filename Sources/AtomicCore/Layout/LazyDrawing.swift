import AtomicGraph

/// What the lazy stacks and grids of a scroll view leave out of the drawing: the views far from what the scroll view
/// shows. They draw nothing and have not appeared.
struct LazyDrawing: @unchecked Sendable {
    /// How far outside the scroll view a view is still drawn, so that it is there when a small change brings it in.
    static let nearby = 120.0
    var margin = Self.nearby

    @TaskLocal static var current = LazyDrawing()

    /// The one in force, for what draws something else with another one or tells it something: nothing around it is kept
    /// from one drawing to another.
    static var followed: LazyDrawing {
        Graph.noteRead()
        return current
    }

    /// What the innermost scroll view shows, in the coordinates being drawn, or `nil` when everything has to be drawn.
    var visible: LayoutRect?
    /// Where the innermost scroll view shows what is in no safe area: what is pinned stays inside.
    var pinningArea: LayoutRect?
    /// What the lazy stack being drawn keeps in sight.
    var pinned: PinnedScrollableViews = []
    /// Whether the line being drawn is the content of a lazy stack.
    var isInLazyStack = false
    /// Whether the innermost scroll view scrolls up and down.
    var scrollsVertically = true
    /// Draws the hidden views too, though they still do nothing. A change with an animation needs them: what it brings
    /// in comes from where it was.
    var drawsHidden = false
    /// The scroll view that shows what is drawn, when it is drawn to be shown.
    var scroll: LazyScroll?
    /// Hears that something was left out.
    var record: Record?

    /// Whether the last drawing left something out.
    final class Record {
        var hasHidden = false
    }

    /// Whether a view drawn in `frame` is too far to be drawn.
    func hides(_ frame: LayoutRect) -> Bool {
        guard let visible else { return false }
        LayoutEngineBox.markDependsOnOrigin()
        return frame.maxX < visible.minX - margin || frame.minX > visible.maxX + margin
            || frame.maxY < visible.minY - margin || frame.minY > visible.maxY + margin
    }

    /// What takes the place of the views left out.
    func standing(for views: [(node: LayoutEngineBox, frame: LayoutRect)], at origin: LayoutPoint) -> [DisplayListItem] {
        guard !views.isEmpty else { return [] }
        record?.hasHidden = true
        let hidden = HiddenViews(views)
        return (drawsHidden ? hidden.picture : []) + [hidden.item(at: origin)]
    }

    /// The items of `body`, drawn like this.
    func draw(_ body: () -> [DisplayListItem]) -> [DisplayListItem] {
        Self.$current.withValue(self, operation: body)
    }
}

extension LayoutEngineBox {
    /// A node whose lazy stacks leave nothing out, because an effect draws them elsewhere than in their frames.
    func drawingEverything() -> LayoutEngineBox {
        redrawing { frame in
            var drawing = LazyDrawing.current
            guard drawing.visible != nil else { return self.items(in: frame) }
            drawing.visible = nil
            return drawing.draw { self.items(in: frame) }
        }
    }
}

/// The views a lazy stack or grid left out, with the frames they would be drawn in.
struct HiddenViews {
    private let views: [(node: LayoutEngineBox, frame: LayoutRect)]
    private let spaces = DrawingCoordinateSpaces.current
    private let region = SafeArea.region

    init(_ views: [(node: LayoutEngineBox, frame: LayoutRect)]) {
        self.views = views
    }

    /// The items of each view, drawn when they are asked for.
    private var drawings: some Sequence<[DisplayListItem]> {
        views.lazy.map { view in
            DrawingCoordinateSpaces.$current.withValue(spaces) {
                SafeArea.$region.withValue(region) { LazyDrawing().draw { view.node.items(in: view.frame) } }
            }
        }
    }

    /// The place of the view that `scrollTo` knows as `id`.
    private func frame(of id: AnyHashable) -> LayoutRect? {
        for items in drawings {
            for item in items {
                if let frame = scrollTargetFrame(for: id, in: item) { return frame }
            }
        }
        return nil
    }

    func contains(region id: UInt64) -> Bool {
        drawings.contains { items in
            items.contains {
                if case let .hitRegion(region)? = $0.content { region.id == id && region.takesKeyboard } else { false }
            }
        }
    }

    /// What stands for the views in the display list, at `origin`.
    func item(at origin: LayoutPoint) -> DisplayListItem {
        hitItem(HitRegion(id: 0, kind: .scrollTarget, virtualScrollTarget: { frame(of: $0) },
                          hidesKeyboardOwner: { contains(region: $0) }),
                frame: LayoutRect(origin: origin, size: .zero), identity: 0)
    }

    /// What is seen of the views, without what they do.
    var picture: [DisplayListItem] {
        drawings.flatMap { items in
            items.filter { item in
                switch item.content {
                case .lifecycle?, .hitRegion?, .accessibility?, .accessibilityEnd?: false
                default: true
                }
            }
        }
    }
}
