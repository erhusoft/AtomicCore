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
/// - Parameter isContainer: Whether it is a container that is built around its content.
func wrapNode(
    _ outputs: inout ViewOutputs,
    owner: Subgraph,
    isContainer: Bool = false,
    _ wrap: @escaping (LayoutEngineBox) -> LayoutEngineBox
) {
    let child = outputs[LayoutOutputKey.self]
    setNode(makeLayoutOutput(in: owner) {
        func around(_ inner: LayoutEngineBox) -> LayoutEngineBox {
            let node = wrap(inner)
            node.inheritTraits(from: inner, isContainer: isContainer)
            return node
        }
        let inner = childEngine(child)
        return isContainer ? around(inner) : inner.changingCells { cell, _ in around(cell) } ?? around(inner)
    }, in: &outputs, owner: owner)
}

/// Replaces the node of `outputs` with one built around it, whatever views it stands for. What goes around a view that is
/// not there is not there either [O: AtomicUI/Probes, `empties`].
func wrapNode(
    _ outputs: inout ViewOutputs,
    in inputs: ViewInputs,
    _ wrap: @escaping (LayoutEngineBox) -> LayoutEngineBox
) {
    let container = inputs.containerAround
    wrapNode(&outputs, owner: inputs.owner) { container != 0 && $0.isNothing ? $0 : wrap($0) }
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
    let child = outputs[LayoutOutputKey.self], container = inputs.modifiedContainer
    setNode(makeLayoutOutput(in: inputs.owner) {
        func around(_ inner: LayoutEngineBox, _ index: Int) -> LayoutEngineBox {
            if let row = inner.changingCells({ which == .each || $1 == 0 ? around($0, index + $1) : $0 }) { return row }
            // A modifier on nothing is nothing among other views, though it may see a change.
            if container != 0, inner.isNothing {
                guard which == .first else { return inner }
                return .nothing(noting: wrap(inner, index).items(in: LayoutRect(size: .zero)).filter(\.isChangeMarker))
            }
            let node = wrap(inner, index)
            node.inheritTraits(from: inner)
            return node
        }
        /// Around each of the views that `inner` stands for, `before` being how many there are before them.
        func aroundEach(_ inner: LayoutEngineBox, _ before: Int) -> (node: LayoutEngineBox, count: Int) {
            guard container != 0, let parts = inner.parts, parts.modified == container, !parts.views.isEmpty else {
                return (around(inner, before), 1)
            }
            let first = parts.views.firstIndex { !$0.isNothing } ?? 0
            var count = 0
            let views = parts.views.enumerated().map { index, view in
                guard which == .each || index == first else { return view }
                let (node, more) = aroundEach(view, before + count)
                count += more
                return node
            }
            let node = parts.arranging(views)
            node.inheritMarks(from: inner)
            return (node, count)
        }
        return aroundEach(childEngine(child), 0).node
    }, in: &outputs, owner: inputs.owner)
}

extension LayoutEngineBox {
    /// A row of a grid. The grid only takes its cells, which are all of the row there is.
    static func gridRow(_ cells: [LayoutEngineBox], alignment: VerticalAlignment?) -> LayoutEngineBox {
        let row = StackNode.engine(children: cells, arrangement: .row(spacing: { nil }, alignment: { alignment ?? .center }))
        let present = cells.filter { !$0.isNothing }
        row.gridCells = present
        row.spacingSource = .made { .line(present, horizontal: true, inGrid: true) }
        row.gridRowAlignment = alignment
        return row
    }

    /// The node with its first view changed, when it stands for several of them, which go on being for the container
    /// around; or all of it changed.
    func changingFirst(_ change: (LayoutEngineBox) -> LayoutEngineBox) -> LayoutEngineBox {
        guard let parts, parts.views.count > 1, let first = parts.views.firstIndex(where: { !$0.isNothing }) else {
            return change(self)
        }
        var views = parts.views
        let inner = views[first]
        views[first] = inner.changingFirst(change)
        views[first].lazyRows = inner.lazyRows
        views[first].inheritTraits(from: inner)
        let node = parts.arranging(views)
        node.notes = notes
        return node
    }

    /// The row of a grid that this is with each of its cells changed, or `nil` when it is not one. What is put around a
    /// row goes around each of its cells.
    func changingCells(_ change: (LayoutEngineBox, _ index: Int) -> LayoutEngineBox) -> LayoutEngineBox? {
        guard let cells = gridCells else { return nil }
        let changed = cells.enumerated().map { change($1, $0) }
        return zip(cells, changed).allSatisfy({ $0 === $1 }) ? self : .gridRow(changed, alignment: gridRowAlignment)
    }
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
        let node = LayoutEngineBox(priority: priority, measure: { self.size($0) }, place: { frame, proposal in
            // A size asked for twice is answered by the node, and its view would be placed for what it was asked last.
            _ = self.size(proposal)
            return draw(frame)
        })
        node.contentHitShapes = contentHitShapes
        return node
    }

    /// A lazy stack around the line of its children, as SwiftUI sizes it: they are as long as they like, it takes the
    /// whole breadth it is offered or, with none on offer, the one of its first view, and it is whole points long.
    func fillingAcross(
        vertical: Bool, factor: Double, pinned: PinnedScrollableViews,
        spacing givenSpacing: CGFloat? = nil, window: LazyViewportWindow? = nil
    ) -> LayoutEngineBox {
        func breadth(_ proposal: ProposedLayoutSize) -> CGFloat {
            if let offered = vertical ? proposal.width : proposal.height { return offered }
            let first = (firstInLine ?? self).size(.unspecified)
            return vertical ? first.width : first.height
        }
        func inside(_ proposal: ProposedLayoutSize) -> ProposedLayoutSize {
            vertical ? ProposedLayoutSize(width: breadth(proposal), height: nil)
                : ProposedLayoutSize(width: nil, height: breadth(proposal))
        }
        /// Whether `node` contains nested `lazyRows` (a lazy `ForEach` inside an outer lazy `ForEach`, such as a
        /// `ForEach` of `Section`s with inner `ForEach`es).
        func containsNestedLazyRows(_ node: LayoutEngineBox, insideLazyRow: Bool) -> Bool {
            let isLazyRow = node.lazyRows != nil
            if insideLazyRow && isLazyRow { return true }
            guard let parts = node.parts else { return false }
            let nextInside = insideLazyRow || isLazyRow
            for child in parts.views {
                if containsNestedLazyRows(child, insideLazyRow: nextInside) { return true }
            }
            return false
        }
        /// Expands transparent lazy-stack groups (`TupleView`, `Group`, `Section`, `ForEach`) into a flat list of
        /// logical leaf items while leaving explicit nested stacks (`VStack`, `HStack`) opaque.
        func flattenLeaves(of node: LayoutEngineBox, into out: inout [LayoutEngineBox]) {
            guard !node.isNothing else { return }
            if let parts = node.parts, parts.isLine, parts.container != 0 || parts.modified != 0 {
                for child in parts.views { flattenLeaves(of: child, into: &out) }
            } else {
                out.append(node)
            }
        }
        struct FlatEntry {
            var node: LayoutEngineBox
            var span: LazyRowSpan?
            var firstLine: Int
            var lineCount: Int
            var size: LayoutSize
            var places: RowPlaces?
            var gapAfter: Double
            var isMade: Bool { span?.isMade != false }
        }
        func buildEntries(for proposal: ProposedLayoutSize, offeredBreadth: Double) -> (entries: [FlatEntry], totalLines: Int) {
            var leaves: [LayoutEngineBox] = []
            flattenLeaves(of: self, into: &leaves)
            var entries: [FlatEntry] = []
            entries.reserveCapacity(leaves.count)
            var lineCursor = 0
            for (idx, leaf) in leaves.enumerated() {
                let gapAfter: Double
                if idx + 1 < leaves.count {
                    gapAfter = givenSpacing.map { Double($0) }
                        ?? leaf.spacing.distance(to: leaves[idx + 1].spacing, horizontal: !vertical)
                } else {
                    gapAfter = 0
                }
                if let span = leaf.lazyRows, !span.isMade {
                    let count = span.positions.count
                    let places = span.unmade?.places(for: offeredBreadth)
                    let sz = leaf.size(proposal)
                    entries.append(FlatEntry(
                        node: leaf, span: span, firstLine: lineCursor, lineCount: count,
                        size: sz, places: places, gapAfter: gapAfter))
                    lineCursor += count
                } else {
                    let sz = leaf.size(proposal)
                    entries.append(FlatEntry(
                        node: leaf, span: leaf.lazyRows, firstLine: lineCursor, lineCount: 1,
                        size: sz, places: nil, gapAfter: gapAfter))
                    lineCursor += 1
                }
            }
            return (entries, lineCursor)
        }
        func main(_ size: LayoutSize) -> Double { vertical ? size.height : size.width }
        func entryIndex(forLine line: Int, in entries: [FlatEntry]) -> Int {
            var low = 0, high = entries.count - 1
            while low < high {
                let mid = (low + high + 1) / 2
                if entries[mid].firstLine <= line { low = mid } else { high = mid - 1 }
            }
            return low
        }
        func lineLength(of line: Int, in entries: [FlatEntry]) -> Double {
            let entry = entries[entryIndex(forLine: line, in: entries)]
            if let places = entry.places { return places.length(of: line - entry.firstLine) }
            return main(entry.size)
        }
        func lineGap(after line: Int, in entries: [FlatEntry]) -> Double {
            let idx = entryIndex(forLine: line, in: entries)
            let entry = entries[idx]
            let offset = line - entry.firstLine
            if offset + 1 < entry.lineCount, let places = entry.places {
                return places.start(of: offset + 1) - places.start(of: offset) - places.length(of: offset)
            }
            return entry.gapAfter
        }

        let measureLine: (ProposedLayoutSize) -> LayoutSize = { proposal in
            let innerProposal = inside(proposal)
            let size = self.size(innerProposal), across = breadth(proposal)
            if let window, self.isLine, !containsNestedLazyRows(self, insideLazyRow: false) {
                window.resetIfGeometryChanged(breadth: across, trackCount: 1)
                let (entries, _) = buildEntries(for: innerProposal, offeredBreadth: across)
                var seedLengths: [Double] = []
                var seedSpacings: [Double] = []
                for entry in entries where entry.isMade && entry.node.sectionPart == nil {
                    if !seedLengths.isEmpty { seedSpacings.append(entry.gapAfter > 0 ? entry.gapAfter : (givenSpacing.map(Double.init) ?? 0)) }
                    seedLengths.append(main(entry.size))
                    if seedLengths.count == 2 { break }
                }
                if seedLengths.count == 2 {
                    // Use the actual gap between the first two seeded rows.
                    let firstIdx = entries.firstIndex { $0.isMade && $0.node.sectionPart == nil } ?? 0
                    seedSpacings = [entries[firstIdx].gapAfter]
                } else {
                    seedSpacings = []
                }
                window.seedIfEmpty(lengths: seedLengths, spacings: seedSpacings)
            }
            return vertical
                ? LayoutSize(width: across, height: size.height.wholePoints)
                : LayoutSize(width: size.width.wholePoints, height: across)
        }
        let placeLine: (LayoutRect, ProposedLayoutSize) -> [DisplayListItem] = { frame, proposal in
            let innerProposal = inside(proposal)
            let offeredBreadth = breadth(proposal)
            let size = self.size(innerProposal)
            let area = LayoutRect(
                x: frame.origin.x + (vertical ? (frame.width - size.width) * factor : 0),
                y: frame.origin.y + (vertical ? 0 : (frame.height - size.height) * factor),
                width: size.width, height: size.height)
            var drawing = LazyDrawing.followed
            guard let visible = drawing.visible, self.isLine else { return self.items(in: area) }
            drawing.isInLazyStack = true
            drawing.pinned = pinned

            guard let window, !containsNestedLazyRows(self, insideLazyRow: false) else { return drawing.draw { self.items(in: area) } }
            let (entries, totalLines) = buildEntries(for: innerProposal, offeredBreadth: offeredBreadth)
            guard totalLines > 0 else { return drawing.draw { self.items(in: area) } }

            let origin = vertical ? area.origin.y : area.origin.x
            let visibleStart = vertical ? visible.minY : visible.minX
            let visibleEnd = vertical ? visible.maxY : visible.maxX
            let targetMin = visibleStart - origin
            let targetMax = visibleEnd - origin
            let viewportLength = visibleEnd - visibleStart
            let contentLength = vertical ? size.height : size.width

            let resolution = window.resolve(
                breadth: offeredBreadth,
                trackCount: 1,
                targetMin: targetMin,
                targetMax: targetMax,
                viewportLength: viewportLength,
                contentLength: contentLength,
                totalLines: totalLines,
                lineLength: { lineLength(of: $0, in: entries) },
                gapAfter: { lineGap(after: $0, in: entries) }
            )

            // Collect pinned footer lengths (matching SwiftUI, which records pinned footers placed at the viewport end).
            func pinnedFooterLengths(starts: [Double], ends: [Double]) -> [Double] {
                guard pinned.contains(.sectionFooters), let pinArea = drawing.pinningArea else { return [] }
                let seen = vertical ? (start: Double(pinArea.minY), end: Double(pinArea.maxY))
                    : (start: Double(pinArea.minX), end: Double(pinArea.maxX))
                let pins = PinnedSections(
                    entries.indices.map { (entries[$0].node, origin + starts[$0], origin + ends[$0]) },
                    pinned, seen: seen)
                var extra: [Double] = []
                for idx in entries.indices where entries[idx].node.sectionPart == .footer && pins.shifts[idx] != nil {
                    let unpinnedStart = starts[idx]
                    let unpinnedEnd = ends[idx]
                    // Only add when not already counted in the unpinned visible range.
                    if unpinnedEnd <= targetMin || unpinnedStart >= targetMax {
                        extra.append(main(entries[idx].size))
                    }
                }
                return extra
            }

            if resolution.exactFromZero {
                var starts = Array(repeating: 0.0, count: entries.count)
                var ends = Array(repeating: 0.0, count: entries.count)
                var cursor = 0.0
                var firstVisLine: Int?, lastVisLine = 0
                var firstVisPos = 0.0, lastVisPos = 0.0
                var allVisibleMade = true
                var observedLengths: [Double] = []
                var observedSpacings: [Double] = []
                var walkedCount = 0
                for idx in entries.indices {
                    let entry = entries[idx]
                    starts[idx] = cursor
                    ends[idx] = cursor + main(entry.size)
                    if entry.isMade {
                        let start = starts[idx], end = ends[idx]
                        if end > targetMin && start < targetMax {
                            if firstVisLine == nil {
                                firstVisLine = entry.firstLine
                                firstVisPos = start
                            }
                            lastVisLine = entry.firstLine + 1
                            lastVisPos = end
                        }
                        if entry.firstLine >= resolution.walkStartLine && start < targetMax {
                            if walkedCount > 0 { observedSpacings.append(entries[idx - 1].gapAfter) }
                            observedLengths.append(main(entry.size))
                            walkedCount += 1
                        }
                    } else if let places = entry.places, places.end > 0 {
                        let spanStart = starts[idx]
                        if spanStart + places.end > targetMin && spanStart < targetMax {
                            allVisibleMade = false
                            let from = max(0, Int(places.position(at: targetMin - spanStart).rounded(.down)))
                            let to = min(entry.lineCount, Int(places.position(at: targetMax - spanStart).rounded(.up)))
                            if from < to {
                                if firstVisLine == nil {
                                    firstVisLine = entry.firstLine + from
                                    firstVisPos = spanStart + places.start(of: from)
                                }
                                lastVisLine = entry.firstLine + to
                                let lastOffset = to - 1
                                lastVisPos = spanStart + places.start(of: lastOffset) + places.length(of: lastOffset)
                            }
                        }
                    }
                    cursor = ends[idx] + entry.gapAfter
                }
                observedLengths += pinnedFooterLengths(starts: starts, ends: ends)
                let placedWindow = firstVisLine.map {
                    LazyViewportWindow.PlacedWindow(
                        firstLine: $0, lastLine: lastVisLine, firstPos: firstVisPos, lastPos: lastVisPos)
                }
                window.record(
                    targetMin: targetMin, sameOffset: resolution.sameOffset, wasJump: resolution.wasJump,
                    allVisibleMade: allVisibleMade,
                    window: placedWindow, observedLengths: observedLengths, observedSpacings: observedSpacings,
                    scroll: drawing.scroll)
                return drawing.draw { self.items(in: area) }
            }

            // Shifted / jumped draw: place lines starting at `(resolution.startLine, resolution.startPos)` and skip
            // non-pinned lines before `resolution.startLine` [O: AtomicUI/Probes, `lazy-grids`].
            let startEntryIdx = entryIndex(forLine: resolution.startLine, in: entries)
            let startOffsetInEntry = resolution.startLine - entries[startEntryIdx].firstLine
            var starts = Array(repeating: 0.0, count: entries.count)
            var ends = Array(repeating: 0.0, count: entries.count)

            // Position entries at and after `startEntryIdx` forward from `resolution.startPos`.
            var cursor = resolution.startPos
            if startOffsetInEntry > 0, let places = entries[startEntryIdx].places {
                starts[startEntryIdx] = cursor - places.start(of: startOffsetInEntry)
                ends[startEntryIdx] = starts[startEntryIdx] + main(entries[startEntryIdx].size)
                cursor = ends[startEntryIdx] + entries[startEntryIdx].gapAfter
            } else {
                starts[startEntryIdx] = cursor
                ends[startEntryIdx] = cursor + main(entries[startEntryIdx].size)
                cursor = ends[startEntryIdx] + entries[startEntryIdx].gapAfter
            }
            for idx in (startEntryIdx + 1)..<entries.count {
                starts[idx] = cursor
                ends[idx] = cursor + main(entries[idx].size)
                cursor = ends[idx] + entries[idx].gapAfter
            }
            // Position entries before `startEntryIdx` backward from `starts[startEntryIdx]` solely for pinning bounds.
            cursor = starts[startEntryIdx]
            for idx in stride(from: startEntryIdx - 1, through: 0, by: -1) {
                cursor -= entries[idx].gapAfter + main(entries[idx].size)
                starts[idx] = cursor
                ends[idx] = cursor + main(entries[idx].size)
            }

            var pins: PinnedSections?
            if !pinned.isEmpty, let pinArea = drawing.pinningArea {
                let seen = vertical ? (start: Double(pinArea.minY), end: Double(pinArea.maxY))
                    : (start: Double(pinArea.minX), end: Double(pinArea.maxX))
                pins = PinnedSections(
                    entries.indices.map { (entries[$0].node, origin + starts[$0], origin + ends[$0]) },
                    pinned, seen: seen)
            }

            var parts: [(LayoutEngineBox, [DisplayListItem])] = []
            var pinnedParts: [(LayoutEngineBox, [DisplayListItem])] = []
            var hidden: [(node: LayoutEngineBox, frame: LayoutRect)] = []
            var firstVisLine: Int?, lastVisLine = resolution.startLine
            var firstVisPos = resolution.startPos, lastVisPos = resolution.startPos
            var allVisibleMade = true
            var observedLengths: [Double] = []
            var observedSpacings: [Double] = []

            for idx in entries.indices {
                let entry = entries[idx]
                let childSize = entry.size
                let crossInset = vertical
                    ? (area.width - childSize.width) * factor
                    : (area.height - childSize.height) * factor

                if let shift = pins?.shifts[idx] {
                    let along = starts[idx] + shift
                    let rect = vertical
                        ? LayoutRect(x: area.origin.x + crossInset, y: area.origin.y + along, width: childSize.width, height: childSize.height)
                        : LayoutRect(x: area.origin.x + along, y: area.origin.y + crossInset, width: childSize.width, height: childSize.height)
                    var insideDrawing = drawing
                    insideDrawing.isInLazyStack = false
                    pinnedParts.append((entry.node, insideDrawing.draw { entry.node.items(in: rect) }))
                    continue
                }
                if idx < startEntryIdx {
                    let rect = vertical
                        ? LayoutRect(x: area.origin.x + crossInset, y: area.origin.y + starts[idx], width: childSize.width, height: childSize.height)
                        : LayoutRect(x: area.origin.x + starts[idx], y: area.origin.y + crossInset, width: childSize.width, height: childSize.height)
                    if let span = entry.span {
                        if span.isMade {
                            // Keep far-row release and keyboard-focus tracking active for skipped made rows.
                            drawing.scroll?.place(span, in: rect, breadth: offeredBreadth, vertical: vertical, spacing: entry.gapAfter, drawing: drawing)
                            hidden.append((entry.node, rect))
                        } else {
                            // Preserve virtual scrollTo targets without materializing skipped unmade rows.
                            parts.append((entry.node, entry.node.items(in: rect)))
                        }
                    } else {
                        hidden.append((entry.node, rect))
                    }
                    continue
                }

                if let span = entry.span, !span.isMade {
                    let sliceOffset = idx == startEntryIdx ? startOffsetInEntry : 0
                    let places = entry.places ?? RowPlaces()
                    let subOriginAlong = starts[idx] + places.start(of: sliceOffset)
                    let subLength = max(0, main(childSize) - places.start(of: sliceOffset))
                    let subRect = vertical
                        ? LayoutRect(x: area.origin.x + crossInset, y: area.origin.y + subOriginAlong, width: childSize.width, height: subLength)
                        : LayoutRect(x: area.origin.x + subOriginAlong, y: area.origin.y + crossInset, width: subLength, height: childSize.height)
                    if sliceOffset > 0 {
                        let remaining = span.positions.count - sliceOffset
                        if remaining > 0 {
                            let slicedSpan = LazyRowSpan(
                                rows: span.rows,
                                positions: (span.positions.lowerBound + sliceOffset)..<span.positions.upperBound,
                                unmade: span.unmade?.sliced(count: remaining))
                            drawing.scroll?.place(slicedSpan, in: subRect, breadth: offeredBreadth, vertical: vertical, spacing: entry.gapAfter, drawing: drawing)
                            parts.append((entry.node, [unmadeRowsItem(span, at: LayoutPoint(
                                x: area.origin.x + (vertical ? crossInset : starts[idx]),
                                y: area.origin.y + (vertical ? starts[idx] : crossInset))) { offset in
                                let start = places.start(of: offset), len = places.length(of: offset)
                                return vertical
                                    ? LayoutRect(x: area.origin.x + crossInset, y: area.origin.y + starts[idx] + start, width: 0, height: len)
                                    : LayoutRect(x: area.origin.x + starts[idx] + start, y: area.origin.y + crossInset, width: len, height: 0)
                            }]))
                        }
                    } else {
                        drawing.scroll?.place(span, in: subRect, breadth: offeredBreadth, vertical: vertical, spacing: entry.gapAfter, drawing: drawing)
                        parts.append((entry.node, entry.node.items(in: subRect)))
                    }
                    if places.end > 0, starts[idx] + places.end > targetMin, subOriginAlong < targetMax {
                        allVisibleMade = false
                        let from = max(sliceOffset, Int(places.position(at: targetMin - starts[idx]).rounded(.down)))
                        let to = min(entry.lineCount, Int(places.position(at: targetMax - starts[idx]).rounded(.up)))
                        if from < to {
                            if firstVisLine == nil {
                                firstVisLine = entry.firstLine + from
                                firstVisPos = starts[idx] + places.start(of: from)
                            }
                            lastVisLine = entry.firstLine + to
                            let lastOffset = to - 1
                            lastVisPos = starts[idx] + places.start(of: lastOffset) + places.length(of: lastOffset)
                        }
                    }
                    continue
                }

                let rect = vertical
                    ? LayoutRect(x: area.origin.x + crossInset, y: area.origin.y + starts[idx], width: childSize.width, height: childSize.height)
                    : LayoutRect(x: area.origin.x + starts[idx], y: area.origin.y + crossInset, width: childSize.width, height: childSize.height)
                if let span = entry.span {
                    drawing.scroll?.place(span, in: rect, breadth: offeredBreadth, vertical: vertical, spacing: entry.gapAfter, drawing: drawing)
                }
                if ends[idx] > targetMin && starts[idx] < targetMax {
                    if firstVisLine == nil {
                        firstVisLine = entry.firstLine
                        firstVisPos = starts[idx]
                    } else {
                        observedSpacings.append(entries[idx - 1].gapAfter)
                    }
                    lastVisLine = entry.firstLine + 1
                    lastVisPos = ends[idx]
                    observedLengths.append(main(childSize))
                }
                if drawing.hides(rect) {
                    hidden.append((entry.node, rect))
                } else {
                    var insideDrawing = drawing
                    insideDrawing.isInLazyStack = false
                    parts.append((entry.node, insideDrawing.draw { entry.node.items(in: rect) }))
                }
            }
            observedLengths += pinnedFooterLengths(starts: starts, ends: ends)
            let placedWindow = firstVisLine.map {
                LazyViewportWindow.PlacedWindow(
                    firstLine: $0, lastLine: lastVisLine, firstPos: firstVisPos, lastPos: lastVisPos)
            } ?? LazyViewportWindow.PlacedWindow(
                firstLine: resolution.startLine, lastLine: resolution.startLine + 1,
                firstPos: resolution.startPos, lastPos: resolution.startPos)
            window.record(
                targetMin: targetMin, sameOffset: resolution.sameOffset, wasJump: resolution.wasJump,
                allVisibleMade: allVisibleMade,
                window: placedWindow, observedLengths: observedLengths, observedSpacings: observedSpacings,
                scroll: drawing.scroll)
            return StackNode.inDrawingOrder(parts) + StackNode.inDrawingOrder(pinnedParts)
                + drawing.standing(for: hidden, at: area.origin)
        }
        let node = LayoutEngineBox(measure: measureLine, place: placeLine)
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
