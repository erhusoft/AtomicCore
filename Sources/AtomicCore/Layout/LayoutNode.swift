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

/// The display list of the root node: drawn at its ideal size, or proposed the viewport and centred in it.
func makeViewportDisplayList(
    in owner: Subgraph,
    layout: Attribute<LayoutComputer>,
    viewport: Attribute<LayoutSize?>,
    origin: Attribute<LayoutPoint>,
    drawsHidden: Attribute<Bool>,
    record: LazyDrawing.Record
) -> Attribute<DisplayList> {
    makeDisplayListOutput(in: owner) {
        let engine = layout.value.engine
        record.hasHidden = false
        let drawing = LazyDrawing(drawsHidden: drawsHidden.value, record: record)
        let area = viewport.value
        return DrawingCoordinateSpaces.$current.withValue(DrawingCoordinateSpaces(root: origin.value)) {
            drawRoot(engine, in: area, drawing)
        }
    }
}

private func drawRoot(_ engine: LayoutEngineBox, in viewport: LayoutSize?, _ drawing: LazyDrawing) -> [DisplayListItem] {
    guard let area = viewport else {
        let size = engine.size(ProposedLayoutSize.unspecified)
        return drawing.draw { engine.items(in: LayoutRect(size: size)) }.drawingOverlays(in: size).resolvingMatchedGeometry()
    }
    let size = engine.size(proposing: area)
    return drawing.draw {
        engine.items(in: LayoutRect(
            x: max(0, area.width - size.width) / 2,
            y: max(0, area.height - size.height) / 2,
            width: size.width,
            height: size.height))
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

extension LayoutEngineBox {
    /// A node that keeps the measure of `child` and changes what it draws.
    func redrawing(_ draw: @escaping (LayoutRect) -> [DisplayListItem]) -> LayoutEngineBox {
        let node = LayoutEngineBox(priority: priority, measure: { self.size($0) }, draw: draw)
        node.contentHitShapes = contentHitShapes
        return node
    }

    /// A lazy stack around the line of its children: it takes the whole breadth it is offered, and aligns the line in it.
    /// With none on offer it is as broad as the line.
    func fillingAcross(vertical: Bool, factor: Double) -> LayoutEngineBox {
        let node = LayoutEngineBox(priority: priority, measure: { proposal in
            var size = self.size(proposal)
            if vertical, let width = proposal.width, width.isFinite { size.width = width }
            if !vertical, let height = proposal.height, height.isFinite { size.height = height }
            return size
        }, draw: { frame in
            let size = self.size(proposing: frame.size)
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
