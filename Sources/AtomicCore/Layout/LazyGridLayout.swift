import AtomicGraph

/// Accumulates observed line lengths and inter-line gaps across sizing and placement passes of a lazy grid, matching
/// SwiftUI's lazy stack estimation cache [O: AtomicUI/Probes, `lazy-grids`].
final class LazyGridSizeCache {
    private var lastBreadth: Double?
    private var lastTrackCount = 0
    private var lengths: [Double: Int] = [:]
    private var spacings: [Double: Int] = [:]
    private var lastMeasuredAlong: CGFloat?
    private var lastMeasuredPos = 0.0
    private var lastMeasuredIndex = 0
    private var lastRemainingRows = 0
    private let revision: Attribute<UInt64>
    private weak var host: GraphHost?

    init(in owner: Subgraph, host: GraphHost?) {
        self.revision = owner.apply { Attribute(value: 0 as UInt64) }
        self.host = host
    }

    func readRevision() { _ = revision.value }

    /// Clears accumulated averages when the available breadth or track count changes.
    func resetIfGeometryChanged(breadth: Double, trackCount: Int) {
        let breadthChanged = lastBreadth.map { $0 > 0 && breadth > 0 && abs($0 - breadth) > 1e-4 } ?? false
        if breadthChanged || (lastTrackCount != 0 && lastTrackCount != trackCount) {
            lengths = [:]
            spacings = [:]
        }
        lastBreadth = breadth
        lastTrackCount = trackCount
    }

    /// Seeds the cache from flat measurement only when no samples have been recorded yet, then computes the rounded-up
    /// estimated extent along the grid axis.
    func estimate(
        measuredPos: Double, measuredIndex: Int, remainingRows: Int,
        localLengths: [Double: Int], localSpacings: [Double: Int]
    ) -> CGFloat {
        if lengths.isEmpty {
            lengths.merge(localLengths, uniquingKeysWith: +)
            spacings.merge(localSpacings, uniquingKeysWith: +)
        }
        lastMeasuredPos = measuredPos
        lastMeasuredIndex = measuredIndex
        lastRemainingRows = remainingRows
        let along = computeAlong(pos: measuredPos, index: measuredIndex, remainingRows: remainingRows)
        lastMeasuredAlong = along
        return along
    }

    /// Merges the line lengths and gaps observed during actual placement, scheduling a re-measure when the rounded-up
    /// estimate for unmeasured remaining lines changes.
    func recordPlacement(lengths placedLengths: [Double: Int], spacings placedSpacings: [Double: Int]) {
        guard !placedLengths.isEmpty else { return }
        lengths.merge(placedLengths, uniquingKeysWith: +)
        spacings.merge(placedSpacings, uniquingKeysWith: +)
        guard lastRemainingRows > 0, let previous = lastMeasuredAlong, let host else { return }
        let updated = computeAlong(pos: lastMeasuredPos, index: lastMeasuredIndex, remainingRows: lastRemainingRows)
        guard updated != previous else { return }
        let weakRevision = WeakAttribute(revision)
        host.enqueueViewportUpdate { _ in weakRevision.attribute?.value &+= 1 }
    }

    private func computeAlong(pos: Double, index: Int, remainingRows: Int) -> CGFloat {
        guard remainingRows > 0 else { return CGFloat(pos).wholePoints }
        let avgLen = Self.weightedAverage(of: lengths) ?? 0
        let avgGap = Self.weightedAverage(of: spacings)
        var total = pos + Double(remainingRows) * (avgLen + (avgGap ?? 0))
        if index == 0, let avgGap { total -= avgGap }
        return CGFloat(total).wholePoints
    }

    private static func weightedAverage(of counts: [Double: Int]) -> Double? {
        var sum = 0.0
        var total = 0
        for (value, count) in counts {
            sum += value * Double(count)
            total += count
        }
        return total > 0 ? sum / Double(total) : nil
    }
}

/// The layout of `LazyVGrid` and `LazyHGrid`. The grid has lines of a given thickness across it, columns in a vertical
/// grid and rows in a horizontal one, and the cells fill one line after another in order.
enum LazyGridLayout {
    /// A column or a row once the adaptive items are spread out.
    private struct Track {
        var length: Double
        /// The gap after it.
        var gap: Double
        var alignment: Alignment
    }

    /// The tracks of `items` in `available` points. An item with no alignment of its own uses `alignment`.
    private static func tracks(
        _ items: [GridItem], alignment inherited: Alignment, available: Double
    ) -> [Track] {
        func gap(_ item: GridItem) -> Double { item.spacing ?? 8 }
        var taken = items.dropLast().reduce(0) { $0 + gap($1) }
        var unsized = 0
        for item in items {
            if case .fixed(let length) = item.size { taken += length } else { unsized += 1 }
        }
        var free = max(0, available - taken)

        /// An equal part of what is left.
        func share() -> Double { free / Double(unsized) }
        func use(_ length: Double) {
            free = max(0, free - length)
            unsized -= 1
        }

        var tracks: [Track] = []
        for item in items {
            let alignment = item.alignment ?? inherited
            switch item.size {
            case .fixed(let length):
                tracks.append(Track(length: length, gap: gap(item), alignment: alignment))
            case .flexible(let minimum, let maximum):
                let length = min(max(share(), minimum), maximum)
                use(length)
                tracks.append(Track(length: length, gap: gap(item), alignment: alignment))
            case .adaptive(let minimum, let maximum):
                let room = share()
                let step = max(1, minimum + gap(item))
                let count = max(1, Int((room + gap(item)) / step))
                let each = (room - gap(item) * Double(count - 1)) / Double(count)
                // Only a single one may be left with less than its minimum: it takes what there is.
                let length = min(each, maximum)
                use(length * Double(count) + gap(item) * Double(count - 1))
                tracks += repeatElement(Track(length: length, gap: gap(item), alignment: alignment), count: count)
            }
        }
        return tracks
    }

    /// The distance between the lines of a grid that sets none: what the cells of a column want between them.
    private static func gap(in cells: [LayoutEngineBox], items: [GridItem], vertical: Bool) -> Double {
        guard vertical, let first = cells.first else { return NodeSpacing.standard }
        let isAdaptive = items.contains { if case .adaptive = $0.size { true } else { false } }
        // How many columns fit is not known yet: the first cell stands for all.
        guard !isAdaptive, cells.count > items.count, !items.isEmpty else {
            return first.spacing.bottom.distance(to: first.spacing.top)
        }
        return zip(cells, cells.dropFirst(items.count)).prefix(items.count).reduce(0) {
            max($0, $1.0.spacing.bottom.distance(to: $1.1.spacing.top))
        }
    }

    /// - Parameters:
    ///   - cells: The views of the grid, in order.
    ///   - vertical: Whether the grid grows downwards, with `items` as its columns.
    ///   - spacing: The gap between one line of cells and the next.
    ///   - pinned: The headers or footers that stay in sight.
    ///   - alignment: Where the tracks go in the spare room across the grid, and the cells in their tracks.
    ///   - cache: Persistent estimation cache shared across sizing and placement passes.
    ///   - window: Persistent scroll viewport placement cache for jump resolution.
    static func engine(
        cells: [LayoutEngineBox], items: [GridItem], vertical: Bool, spacing given: CGFloat?,
        pinned: PinnedScrollableViews, alignment: Alignment, cache: LazyGridSizeCache? = nil,
        window: LazyViewportWindow? = nil
    ) -> LayoutEngineBox {
        let present = cells.filter { !$0.isNothing }
        // The cells that a lazy `ForEach` has not made are there too, `run` being the first of those they are with.
        var slots: [(cell: LayoutEngineBox, span: LazyRowSpan?, run: Int)] = []
        for cell in present {
            guard let span = cell.lazyRows else { slots.append((cell, nil, slots.count)); continue }
            // The first lines say how far apart all of them are.
            span.rows.leading = max(1, items.count * 2)
            let first = slots.count
            for _ in span.positions { slots.append((cell, span, first)) }
        }
        // Without a spacing the lines are as far apart as their cells want, the same distance for all of them.
        let spacing = given.map { Double($0) } ?? gap(in: present.filter { $0.sectionPart == nil }, items: items, vertical: vertical)
        let factor = vertical ? alignment.horizontal.factor : alignment.vertical.factor

        func across(_ size: LayoutSize) -> Double { vertical ? size.width : size.height }
        func along(_ size: LayoutSize) -> Double { vertical ? size.height : size.width }
        func proposal(_ length: Double) -> ProposedLayoutSize {
            vertical ? ProposedLayoutSize(width: length, height: nil) : ProposedLayoutSize(width: nil, height: length)
        }

        struct Solution {
            var tracks: [Track]
            /// Where each slot is: in which line and in which track, or in none when it has the line for itself.
            var places: [(line: Int, track: Int?)]
            /// The length of each line of cells along the grid.
            var lines: [Double]
            /// Which lines had at least one materialized or known-length slot.
            var madeLines: Set<Int>
            /// Which lines have an unmaterialized lazy slot.
            var incompleteLines: Set<Int>
            var across: Double
            var along: Double
        }
        /// Without a breadth on offer, the one of the first line of cells at their ideal sizes.
        func breadth(_ offered: CGFloat?) -> Double {
            if let offered, offered.isFinite { return offered }
            return present.prefix(items.count).reduce(0) { $0 + across($1.size(.unspecified)) }
                + items.dropLast().reduce(0) { $0 + ($1.spacing ?? 8) }
        }
        /// Estimates the grid's extent along its growth axis the way SwiftUI's `LazyStack` does: each `Section` rounds
        /// its content count up to a multiple of `tracks.count` with headers and footers counting as `tracks.count`,
        /// while the flat measurement walk only flushes a line on a header/footer or when `tracks.count` cells fill it
        /// (merging the trailing cell of a section with a following loose cell), and estimates any remaining lines from
        /// the accumulated average [O: AtomicUI/Probes, `lazy-grids`].
        func estimateAlong(_ available: Double) -> (across: Double, along: Double) {
            let tracks = tracks(items, alignment: alignment, available: available)
            let across = tracks.reduce(0) { $0 + $1.length } + tracks.dropLast().reduce(0) { $0 + $1.gap }
            let granularity = tracks.count
            guard granularity > 0 else { return (across, 0) }
            cache?.resetIfGeometryChanged(breadth: available, trackCount: granularity)

            // Estimated total slot count: section content rounds up to a multiple of granularity; headers/footers count
            // as granularity; loose views count as 1.
            var totalCount = 0
            var cursor = 0
            while cursor < slots.count {
                if let section = slots[cursor].cell.section {
                    var contentCount = 0
                    while cursor < slots.count, slots[cursor].cell.section == section {
                        if slots[cursor].cell.sectionPart != nil { totalCount += granularity } else { contentCount += 1 }
                        cursor += 1
                    }
                    if contentCount > 0 {
                        totalCount += ((contentCount + granularity - 1) / granularity) * granularity
                    }
                } else {
                    totalCount += 1
                    cursor += 1
                }
            }

            // Flat measurement walk: does NOT break lines at section boundaries, only on headers/footers or full lines.
            var measuredPos = 0.0
            var measuredLines = 0
            var measuredIndex = 0
            var localLengths: [Double: Int] = [:]
            var localSpacings: [Double: Int] = [:]
            var seedLengths: [Double] = []
            var seedSpacings: [Double] = []
            var groupCount = 0
            var groupLength = 0.0
            var groupHasMade = false
            var groupHasUnmade = false

            func flushGroup() {
                guard groupCount > 0 else { return }
                if groupHasMade {
                    let gap: Double? = measuredLines > 0 ? spacing : nil
                    measuredPos += (gap ?? 0) + groupLength
                    measuredLines += 1
                    measuredIndex += granularity
                    localLengths[groupLength, default: 0] += 1
                    if let gap { localSpacings[gap, default: 0] += 1 }
                    if !groupHasUnmade, seedLengths.count < 2 {
                        if !seedLengths.isEmpty { seedSpacings.append(spacing) }
                        seedLengths.append(groupLength)
                    }
                }
                groupCount = 0
                groupLength = 0
                groupHasMade = false
                groupHasUnmade = false
            }

            let wideBreadth = max(available, across)
            for (index, slot) in slots.enumerated() {
                if slot.cell.sectionPart != nil {
                    flushGroup()
                    let length = slot.span?.isMade != false
                        ? along(slot.cell.size(proposal(wideBreadth)))
                        : slot.span?.knownLength(of: index - slot.run, breadth: wideBreadth)
                    if let length {
                        let gap: Double? = measuredLines > 0 ? spacing : nil
                        measuredPos += (gap ?? 0) + length
                        measuredLines += 1
                        measuredIndex += granularity
                    }
                } else {
                    let trackBreadth = tracks[groupCount].length
                    let length = slot.span?.isMade != false
                        ? along(slot.cell.size(proposal(trackBreadth)))
                        : slot.span?.knownLength(of: index - slot.run, breadth: trackBreadth)
                    if let length {
                        groupHasMade = true
                        groupLength = max(groupLength, length)
                    } else {
                        groupHasUnmade = true
                    }
                    groupCount += 1
                    if groupCount == granularity { flushGroup() }
                }
            }
            flushGroup()
            if let window {
                window.resetIfGeometryChanged(breadth: available, trackCount: granularity)
                window.seedIfEmpty(lengths: seedLengths, spacings: seedSpacings)
            }

            let remaining = max(0, totalCount - measuredIndex)
            let remainingRows = granularity == 1 ? remaining : (remaining + granularity - 1) / granularity
            let along: CGFloat
            if let cache {
                along = cache.estimate(
                    measuredPos: measuredPos, measuredIndex: measuredIndex, remainingRows: remainingRows,
                    localLengths: localLengths, localSpacings: localSpacings)
            } else {
                var sum = 0.0, count = 0
                for (v, c) in localLengths { sum += v * Double(c); count += c }
                let avgLen = count > 0 ? sum / Double(count) : 0
                var gSum = 0.0, gCount = 0
                for (v, c) in localSpacings { gSum += v * Double(c); gCount += c }
                let avgGap: Double? = gCount > 0 ? gSum / Double(gCount) : nil
                var total = measuredPos + Double(remainingRows) * (avgLen + (avgGap ?? 0))
                if measuredIndex == 0, remainingRows > 0, let avgGap { total -= avgGap }
                along = CGFloat(total).wholePoints
            }
            return (across, Double(along))
        }
        func solve(_ available: Double) -> Solution {
            let tracks = tracks(items, alignment: alignment, available: available)
            let across = tracks.reduce(0) { $0 + $1.length } + tracks.dropLast().reduce(0) { $0 + $1.gap }
            var lines: [Double] = [], places: [(line: Int, track: Int?)] = []
            var madeLines: Set<Int> = []
            var incompleteLines: Set<Int> = []
            if !tracks.isEmpty {
                places.reserveCapacity(slots.count)
                // A line with no cell made is as long as the others are on average.
                var unmade: [Int] = []
                var hasMade = false
                var column = 0, isWide = false
                for (index, slot) in slots.enumerated() {
                    // Each section begins a line, and its header and its footer have one of their own.
                    let isNewSection = index > 0 && slots[index - 1].cell.section != slot.cell.section
                    let wasWide = isWide
                    isWide = slot.cell.sectionPart != nil
                    column = index == 0 || isNewSection || wasWide || isWide || column == tracks.count - 1 ? 0 : column + 1
                    if column == 0 {
                        if index > 0 {
                            if hasMade { madeLines.insert(lines.count - 1) } else { unmade.append(lines.count - 1) }
                        }
                        lines.append(0)
                        hasMade = false
                    }
                    places.append((lines.count - 1, isWide ? nil : column))
                    let breadth = isWide ? max(available, across) : tracks[column].length
                    let length = slot.span?.isMade != false ? along(slot.cell.size(proposal(breadth)))
                        : slot.span?.knownLength(of: index - slot.run, breadth: breadth)
                    if let length {
                        hasMade = true
                        lines[lines.count - 1] = max(lines[lines.count - 1], length)
                    } else {
                        incompleteLines.insert(lines.count - 1)
                    }
                }
                if !slots.isEmpty {
                    if hasMade { madeLines.insert(lines.count - 1) } else { unmade.append(lines.count - 1) }
                }
                if !unmade.isEmpty, lines.count > unmade.count {
                    let average = (window?.matches(breadth: available) == true ? window?.averageLength : nil)
                        ?? (lines.reduce(0, +) / Double(lines.count - unmade.count))
                    for line in unmade { lines[line] = average }
                }
            }
            let along = CGFloat(lines.reduce(0, +) + spacing * Double(max(0, lines.count - 1))).wholePoints
            return Solution(
                tracks: tracks, places: places, lines: lines, madeLines: madeLines,
                incompleteLines: incompleteLines, across: across, along: along)
        }

        let node = LayoutEngineBox(measure: { proposed in
            let offered = breadth(vertical ? proposed.width : proposed.height)
            let estimated = estimateAlong(offered)
            // The grid takes the whole breadth it is offered, and places its tracks inside it.
            let breadth = max(offered, estimated.across)
            return vertical
                ? LayoutSize(width: breadth, height: estimated.along)
                : LayoutSize(width: estimated.along, height: breadth)
        }, draw: { frame in
            let breadth = vertical ? frame.width : frame.height
            let solution = solve(breadth)
            if let cache, !solution.madeLines.isEmpty {
                var placedLengths: [Double: Int] = [:]
                var placedSpacings: [Double: Int] = [:]
                var seenMade = false
                for lineIndex in solution.lines.indices where solution.madeLines.contains(lineIndex) {
                    placedLengths[solution.lines[lineIndex], default: 0] += 1
                    if seenMade { placedSpacings[spacing, default: 0] += 1 }
                    seenMade = true
                }
                cache.recordPlacement(lengths: placedLengths, spacings: placedSpacings)
            }
            var drawn: [DisplayListItem] = []
            let drawing = LazyDrawing.followed
            var hidden: [(node: LayoutEngineBox, frame: LayoutRect)] = []
            let whole = max(breadth, solution.across), first = (breadth - solution.across) * factor
            var starts: [Double] = [], columns: [Double] = [], next = 0.0
            for line in solution.lines {
                starts.append(next)
                next += line + spacing
            }
            var startLine = 0
            var resolution: LazyViewportWindow.Resolution?
            if let window, let visible = drawing.visible, !solution.lines.isEmpty {
                let origin = vertical ? frame.origin.y : frame.origin.x
                let targetMin = (vertical ? visible.minY : visible.minX) - origin
                let viewportLength = vertical ? visible.height : visible.width
                let targetMax = targetMin + viewportLength
                let contentLength = vertical ? frame.height : frame.width
                let resolved = window.resolve(
                    breadth: breadth,
                    trackCount: solution.tracks.count,
                    targetMin: targetMin,
                    targetMax: targetMax,
                    viewportLength: viewportLength,
                    contentLength: contentLength,
                    totalLines: solution.lines.count,
                    lineLength: { solution.lines[$0] },
                    gapAfter: { _ in spacing }
                )
                resolution = resolved
                if !resolved.exactFromZero {
                    startLine = resolved.startLine
                    starts[startLine] = resolved.startPos
                    for l in (startLine + 1)..<solution.lines.count {
                        starts[l] = starts[l - 1] + solution.lines[l - 1] + spacing
                    }
                    for l in stride(from: startLine - 1, through: 0, by: -1) {
                        starts[l] = starts[l + 1] - spacing - solution.lines[l]
                    }
                }
            }
            next = first
            for track in solution.tracks {
                columns.append(next)
                next += track.length + track.gap
            }
            var pins: PinnedSections?, stuck: [DisplayListItem] = []
            if !pinned.isEmpty, !solution.tracks.isEmpty, let area = drawing.pinningArea {
                let origin = vertical ? frame.origin.y : frame.origin.x
                pins = PinnedSections(zip(slots, solution.places).map { slot, place in
                    (slot.cell, origin + starts[place.line], origin + starts[place.line] + solution.lines[place.line])
                }, pinned, seen: vertical ? (area.minY, area.maxY) : (area.minX, area.maxX))
            }
            if let window, let visible = drawing.visible, let resolved = resolution, !solution.lines.isEmpty {
                let origin = vertical ? frame.origin.y : frame.origin.x
                let targetMin = (vertical ? visible.minY : visible.minX) - origin
                let targetMax = targetMin + (vertical ? visible.height : visible.width)
                var firstVisLine: Int?, lastVisLine = startLine
                var firstVisPos = starts[startLine], lastVisPos = starts[startLine]
                var allVisibleMade = true
                var observedLengths: [Double] = []
                var observedSpacings: [Double] = []
                var walkedCount = 0
                for l in startLine..<solution.lines.count {
                    let s = starts[l], e = s + solution.lines[l]
                    if e > targetMin && s < targetMax {
                        if solution.incompleteLines.contains(l) { allVisibleMade = false }
                        if firstVisLine == nil {
                            firstVisLine = l
                            firstVisPos = s
                        }
                        lastVisLine = l + 1
                        lastVisPos = e
                    }
                    if l >= resolved.walkStartLine && s < targetMax && solution.madeLines.contains(l) && !solution.incompleteLines.contains(l) {
                        if walkedCount > 0 { observedSpacings.append(spacing) }
                        observedLengths.append(solution.lines[l])
                        walkedCount += 1
                    }
                }
                if let pins, pinned.contains(.sectionFooters) {
                    var seenFooterLines: Set<Int> = []
                    for (idx, slot) in slots.enumerated() where slot.cell.sectionPart == .footer && pins.shifts[idx] != nil {
                        let l = solution.places[idx].line
                        if seenFooterLines.insert(l).inserted {
                            let s = starts[l], e = s + solution.lines[l]
                            if e <= targetMin || s >= targetMax { observedLengths.append(solution.lines[l]) }
                        }
                    }
                }
                let placedWindow = firstVisLine.map {
                    LazyViewportWindow.PlacedWindow(firstLine: $0, lastLine: lastVisLine, firstPos: firstVisPos, lastPos: lastVisPos)
                } ?? LazyViewportWindow.PlacedWindow(
                    firstLine: startLine, lastLine: startLine + 1, firstPos: starts[startLine], lastPos: starts[startLine])
                window.record(
                    targetMin: targetMin, sameOffset: resolved.sameOffset, wasJump: resolved.wasJump,
                    allVisibleMade: allVisibleMade,
                    window: placedWindow, observedLengths: observedLengths, observedSpacings: observedSpacings,
                    scroll: drawing.scroll)
            }
            // Where each slot is, for the cells that are not made.
            var frames: [LayoutRect] = []
            for (index, (cell, span, run)) in slots.enumerated() where !solution.tracks.isEmpty {
                let line = solution.places[index].line, column = solution.places[index].track
                let track = column.map { solution.tracks[$0] } ?? Track(length: whole, gap: 0, alignment: alignment)
                let length = solution.lines[line], offset = column.map { columns[$0] } ?? 0
                let position = starts[line] + (pins?.shifts[index] ?? 0)
                let corner = LayoutPoint(x: frame.origin.x + (vertical ? offset : position),
                                         y: frame.origin.y + (vertical ? position : offset))
                let slot = vertical
                    ? LayoutSize(width: track.length, height: length)
                    : LayoutSize(width: length, height: track.length)
                let place = LayoutRect(origin: corner, size: slot)
                if line < startLine && pins?.shifts[index] == nil {
                    if let span {
                        if span.isMade {
                            drawing.scroll?.place(span, in: place, breadth: track.length, vertical: vertical, spacing: spacing, drawing: drawing)
                            hidden.append((cell, place))
                        } else {
                            frames.append(place)
                            if index == slots.count - 1 || slots[index + 1].run != run {
                                let runFrames = frames
                                frames = []
                                if let whole = cell.lazyRows { drawn.append(unmadeRowsItem(whole, at: runFrames[0].origin) { runFrames[$0] }) }
                            }
                        }
                    } else {
                        hidden.append((cell, place))
                    }
                    continue
                }
                if let span {
                    drawing.scroll?.place(span.isMade ? span : span.row(index - run), in: place, breadth: track.length,
                                          vertical: vertical, spacing: spacing, drawing: drawing)
                    if !span.isMade {
                        frames.append(place)
                        if index == slots.count - 1 || slots[index + 1].run != run {
                            let run = frames
                            frames = []
                            if let whole = cell.lazyRows { drawn.append(unmadeRowsItem(whole, at: run[0].origin) { run[$0] }) }
                        }
                        continue
                    }
                }
                // As long as its line, so that what grows fills it. With a single track each line is its own view, which is
                // offered only the breadth, as in a lazy stack [O: AtomicUI/Probes, `lazy-grids`].
                let size = solution.tracks.count == 1
                    ? cell.size(vertical ? ProposedLayoutSize(width: slot.width, height: nil) : ProposedLayoutSize(width: nil, height: slot.height))
                    : cell.size(proposing: slot)
                let region = LayoutRect(
                    x: corner.x + (slot.width - size.width) * track.alignment.horizontal.factor,
                    y: corner.y + (slot.height - size.height) * track.alignment.vertical.factor,
                    width: size.width,
                    height: size.height)
                if pins?.shifts[index] != nil {
                    stuck += cell.items(in: region)
                } else if drawing.hides(region) {
                    hidden.append((cell, region))
                } else {
                    drawn += cell.items(in: region)
                }
            }
            return drawn + stuck + drawing.standing(for: hidden, at: frame.origin)
        })
        node.spacingSource = .standard
        return node
    }
}
