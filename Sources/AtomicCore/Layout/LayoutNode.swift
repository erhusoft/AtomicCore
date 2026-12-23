import AtomicGraph

/// The outputs of a view that measures and draws through `engine`, following what `engine` reads. The engine must
/// capture the values it uses rather than read attributes while measuring or drawing.
///
/// The display list output is the node drawn at its ideal size; a container ignores it and asks the engine to draw in
/// the frame it assigns.
func makeNodeOutputs(in owner: Subgraph, engine: @escaping () -> LayoutEngineBox) -> ViewOutputs {
    var outputs = ViewOutputs()
    setNode(makeLayoutOutput(in: owner, engine: engine), in: &outputs, owner: owner)
    return outputs
}

/// Publishes `layout` as the node of `outputs`, with the display list that follows from it.
func setNode(_ layout: Attribute<LayoutComputer>, in outputs: inout ViewOutputs, owner: Subgraph) {
    outputs[LayoutOutputKey.self] = layout
    outputs[DisplayListOutputKey.self] = makeDisplayListOutput(in: owner) {
        let engine = layout.value.engine
        return engine.items(in: LayoutRect(size: engine.size(ProposedLayoutSize.unspecified)))
    }
}

/// The display list of the root node: drawn at its ideal size, or proposed the viewport, less what is not safe of it, and
/// centred there.
func makeViewportDisplayList(
    in owner: Subgraph,
    layout: Attribute<LayoutComputer>,
    viewport: Attribute<LayoutSize?>,
    origin: Attribute<LayoutPoint>,
    safeArea: Attribute<LayoutInsets>,
    drawsHidden: Attribute<Bool>,
    record: LazyDrawing.Record
) -> Attribute<DisplayList> {
    makeDisplayListOutput(in: owner) {
        let engine = layout.value.engine
        record.hasHidden = false
        let drawing = LazyDrawing(drawsHidden: drawsHidden.value, record: record)
        let area = viewport.value, insets = safeArea.value
        return DrawingCoordinateSpaces.$current.withValue(DrawingCoordinateSpaces(root: origin.value)) {
            drawRoot(engine, in: area, insets, drawing)
        }
    }
}

private func drawRoot(_ engine: LayoutEngineBox, in viewport: LayoutSize?, _ insets: LayoutInsets,
                      _ drawing: LazyDrawing) -> [DisplayListItem] {
    guard let area = viewport else {
        let size = engine.size(ProposedLayoutSize.unspecified)
        return drawing.draw { engine.items(in: LayoutRect(size: size)) }.drawingOverlays(in: size).resolvingMatchedGeometry()
    }
    let room = LayoutSize(width: max(0, area.width - insets.horizontal), height: max(0, area.height - insets.vertical))
    let size = engine.size(proposing: room)
    let place = LayoutRect(x: insets.leading + (room.width - size.width) / 2, y: insets.top + (room.height - size.height) / 2,
                           width: size.width, height: size.height)
    return drawing.draw {
        insets == .zero ? engine.items(in: place) : SafeArea.draw(engine, in: LayoutRect(size: area), insets: insets, at: place)
    }
        .drawingOverlays(in: area).resolvingMatchedGeometry()
}

/// Replaces the node of `outputs` with one built around it, as a modifier does.
func wrapNode(
    _ outputs: inout ViewOutputs,
    owner: Subgraph,
    _ wrap: @escaping (LayoutEngineBox) -> LayoutEngineBox
) {
    let child = outputs[LayoutOutputKey.self]
    setNode(makeLayoutOutput(in: owner) {
        let inner = childEngine(child)
        let node = wrap(inner)
        node.inheritTraits(from: inner)
        return node
    }, in: &outputs, owner: owner)
}

/// Which of the views of a group a modifier around it goes to.
enum ModifiedParts {
    case each
    /// What only needs one of them to know that they are there.
    case first
}

/// Replaces the node of `outputs` with one built around it. When it stands for several views of the container around, as
/// a `Group` does, the modifier is around each of them.
/// - Parameter wrap: Gets how many views there are before it too, to tell what it draws around each.
func wrapNode(
    _ outputs: inout ViewOutputs,
    inputs: ViewInputs,
    _ which: ModifiedParts = .each,
    _ wrap: @escaping (LayoutEngineBox, _ index: Int) -> LayoutEngineBox
) {
    let child = outputs[LayoutOutputKey.self], container = inputs.containerAround
    setNode(makeLayoutOutput(in: inputs.owner) {
        func around(_ inner: LayoutEngineBox, _ index: Int) -> LayoutEngineBox {
            let node = wrap(inner, index)
            node.inheritTraits(from: inner)
            return node
        }
        let inner = childEngine(child)
        guard container != 0, let parts = inner.parts, parts.container == container, !parts.views.isEmpty else {
            return around(inner, 0)
        }
        return parts.arranging(parts.views.enumerated().map { index, view in
            which == .each || index == 0 ? around(view, index) : view
        })
    }, in: &outputs, owner: inputs.owner)
}

extension Array where Element == DisplayListItem {
    /// The items of the copy number `index` of what draws them, which are not the ones of the first.
    func copied(_ index: Int) -> [DisplayListItem] {
        guard index > 0 else { return self }
        return map { item in
            var item = item
            item.identity = item.identity.copied(index)
            return item
        }
    }
}

extension UInt32 {
    /// The identity of the copy number `index`.
    func copied(_ index: Int) -> UInt32 { self &+ UInt32(truncatingIfNeeded: index) &* 0x9E37_79B9 }
}

extension CGFloat {
    /// The next whole number of points, but for what is lost in adding.
    var wholePoints: CGFloat { Swift.max(0, (self - 0.0001).rounded(.up)) }
}

extension LayoutEngineBox {
    /// A node that keeps the measure of `child` and changes what it draws.
    func redrawing(_ draw: @escaping (LayoutRect) -> [DisplayListItem]) -> LayoutEngineBox {
        let node = LayoutEngineBox(priority: priority, measure: { self.size($0) }, draw: draw)
        node.contentHitShapes = contentHitShapes
        return node
    }

    /// A lazy stack around the line of its children, as SwiftUI sizes it: they are as long as they like, it takes the
    /// whole breadth it is offered or, with none on offer, the one of its first view, and it is whole points long.
    func fillingAcross(vertical: Bool, factor: Double) -> LayoutEngineBox {
        func breadth(_ proposal: ProposedLayoutSize) -> CGFloat {
            if let offered = vertical ? proposal.width : proposal.height { return offered }
            let first = (firstInLine ?? self).size(.unspecified)
            return vertical ? first.width : first.height
        }
        func inside(_ proposal: ProposedLayoutSize) -> ProposedLayoutSize {
            vertical ? ProposedLayoutSize(width: breadth(proposal), height: nil)
                : ProposedLayoutSize(width: nil, height: breadth(proposal))
        }
        let node = LayoutEngineBox(priority: priority, measure: { proposal in
            let size = self.size(inside(proposal)), across = breadth(proposal)
            return vertical
                ? LayoutSize(width: across.isFinite ? across : size.width, height: size.height.wholePoints)
                : LayoutSize(width: size.width.wholePoints, height: across.isFinite ? across : size.height)
        }, place: { frame, proposal in
            let size = self.size(inside(proposal))
            let area = LayoutRect(
                x: frame.origin.x + (vertical ? (frame.width - size.width) * factor : 0),
                y: frame.origin.y + (vertical ? 0 : (frame.height - size.height) * factor),
                width: size.width, height: size.height)
            var drawing = LazyDrawing.current
            guard drawing.visible != nil, self.isLine else { return self.items(in: area) }
            drawing.isInLazyStack = true
            return drawing.draw { self.items(in: area) }
        })
        node.spacingSource = .standard
        return node
    }

    /// The size of the node proposed exactly `size`.
    func size(proposing size: LayoutSize) -> LayoutSize {
        self.size(ProposedLayoutSize(width: size.width, height: size.height))
    }
}

extension Array where Element == DisplayListItem {
    /// The items moved by `x` and `y`.
    func moved(x: Double, y: Double) -> [DisplayListItem] {
        map { item in
            var item = item
            item.frame.x += x
            item.frame.y += y
            return item
        }
    }

    /// Whether both arrays are the same one, and not only equal.
    func hasSameStorage(as other: [DisplayListItem]) -> Bool {
        withUnsafeBufferPointer { own in
            other.withUnsafeBufferPointer { own.baseAddress == $0.baseAddress && own.count == $0.count }
        }
    }
}
