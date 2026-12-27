import Foundation
import AtomicGraph

private extension LayoutSize {
    /// Whether they are the same but for what is lost in adding.
    func isClose(to other: LayoutSize) -> Bool { abs(width - other.width) <= 0.001 && abs(height - other.height) <= 0.001 }
}

/// How a grid shares out its room, which is not as a stack does [O: AtomicUI/Probes, `grids`].
///
/// Every cell is offered a width and a height at the same time: an equal part of what is left for the columns and for
/// the rows that still have cells to measure. The cells that can grow the least go first, and those that can grow the
/// same together. A column is as wide as its widest cell and a row as tall as its tallest one; what is over several
/// columns, or over all of them, makes them wider by the same amount. At the end, a cell that does not fill its place
/// is asked again, for exactly that place.
final class GridNode {
    private struct Cell {
        let node: LayoutEngineBox
        let row: Int
        let columns: Range<Int>
        /// Whether it is a view that is a row on its own, not in a `GridRow`.
        let isRow: Bool
        /// Whether it is over all the columns, as such a row is.
        let isWhole: Bool
        let unsized: Axis.Set
        let anchor: UnitPoint?
    }

    /// The cells of one priority.
    private struct Group {
        /// Those that are offered the same, the ones that can grow the least first.
        var turns: [[Int]]
        /// How many cells there are to measure in each column and in each row.
        var inColumns: [Int]
        var inRows: [Int]
        /// The columns that are under a cell that begins before them.
        var inner: Set<Int> = []
        /// The columns under a wide cell that are closed when it is measured: those with a cell over them alone, of any
        /// priority, and those under one whose first column has such a cell. The others stay open.
        var own: Set<Int> = []
        /// The most columns that are taken in a row, and the most rows in a column.
        var widest: Int
        var tallest: Int
    }

    private struct Solution {
        var widths: [Double]
        var heights: [Double]
        var size: LayoutSize
        /// What each cell is offered in the end.
        var offers: [ProposedLayoutSize]
    }

    private let cells: [Cell]
    private let rowAlignments: [VerticalAlignment]
    private let columnAlignments: [HorizontalAlignment]
    private let alignment: Alignment
    private let columnGaps: [Double]
    private let rowGaps: [Double]
    /// The groups for the lengths that are proposed: the others do not say how much a cell can grow.
    private var groups: [Axis.Set.RawValue: [Group]] = [:]
    private var last: (proposal: ProposedLayoutSize, solution: Solution)?

    init(rows: [LayoutEngineBox], rowSpacing: CGFloat?, columnSpacing: CGFloat?, alignment: Alignment) {
        self.alignment = alignment
        let count = rows.reduce(0) { max($0, $1.gridCells?.reduce(0) { $0 + $1.gridColumnSpan } ?? 0) }
        let cells = rows.enumerated().flatMap { index, row -> [Cell] in
            func cell(_ node: LayoutEngineBox, _ columns: Range<Int>, isRow: Bool) -> Cell {
                Cell(node: node, row: index, columns: columns, isRow: isRow,
                     isWhole: isRow || columns.count == count && count > 1,
                     unsized: node.layoutValues[GridCellUnsizedAxesKey.self], anchor: node.layoutValues[GridCellAnchorKey.self])
            }
            guard let own = row.gridCells else { return [cell(row, 0..<count, isRow: true)] }
            var column = 0
            return own.map { node in
                defer { column += node.gridColumnSpan }
                return cell(node, column..<column + node.gridColumnSpan, isRow: false)
            }
        }
        self.cells = cells
        rowAlignments = rows.map { $0.gridRowAlignment ?? alignment.vertical }
        let inRows = rows.indices.map { row in cells.filter { $0.row == row } }
        var alignments = Array(repeating: alignment.horizontal, count: count)
        for cell in cells.reversed() where !cell.isRow {
            if let own = cell.node.layoutValues[GridColumnAlignmentKey.self] { alignments[cell.columns.lowerBound] = own }
        }
        columnAlignments = alignments
        // Between two columns, or two rows, there is what the two cells that want the most between them say.
        columnGaps = (1..<max(count, 1)).map { column in
            if let columnSpacing { return Double(columnSpacing) }
            return inRows.reduce(0) { most, row in
                zip(row, row.dropFirst()).first { $1.columns.lowerBound == column }
                    .map { max(most, $0.node.spacing.distance(to: $1.node.spacing, horizontal: true)) } ?? most
            }
        }
        rowGaps = zip(inRows, inRows.dropFirst()).map { row, next in
            if let rowSpacing { return Double(rowSpacing) }
            return row.reduce(0) { most, cell in
                next.reduce(most) { most, other in
                    guard cell.isWhole || other.isWhole || cell.columns.overlaps(other.columns) else { return most }
                    return max(most, cell.node.spacing.distance(to: other.node.spacing, horizontal: false))
                }
            }
        }
    }

    // MARK: The order

    /// How much a cell can grow: in how many directions without an end, and how much in the others. Where both have no
    /// end, the one that takes the most goes first.
    private struct Growth: Comparable {
        var endless = 0
        var length = 0.0

        init(of node: LayoutEngineBox, along axes: Axis.Set) {
            func size(_ length: CGFloat) -> LayoutSize {
                node.size(ProposedLayoutSize(width: axes.contains(.horizontal) ? length : nil,
                                             height: axes.contains(.vertical) ? length : nil))
            }
            let least = size(0), most = size(.infinity)
            if axes.contains(.horizontal) { add(least.width, most.width) }
            if axes.contains(.vertical) { add(least.height, most.height) }
            if endless == 2 { length = -(least.width + least.height) }
        }

        private mutating func add(_ least: Double, _ most: Double) {
            if most.isFinite { length += most - least } else { endless += 1 }
        }

        static func < (one: Growth, other: Growth) -> Bool {
            one.endless != other.endless ? one.endless < other.endless : one.length < other.length
        }
    }

    private func groups(along axes: Axis.Set) -> [Group] {
        if let known = groups[axes.rawValue] { return known }
        let made = makeGroups(along: axes)
        groups[axes.rawValue] = made
        return made
    }

    private func makeGroups(along axes: Axis.Set) -> [Group] {
        let growths = cells.count > 1 && !axes.isEmpty ? cells.map { Growth(of: $0.node, along: axes) } : []
        return Set(cells.map(\.node.priority)).sorted(by: >).map { priority in
            let some = cells.indices.filter { cells[$0].node.priority == priority }
            var group = Group(turns: [], inColumns: columnAlignments.map { _ in 0 }, inRows: rowAlignments.map { _ in 0 },
                              widest: 1, tallest: 1)
            var taken = rowAlignments.map { _ in 0 }, whole = 0
            group.own = Set(cells.filter { !$0.isWhole && $0.columns.count == 1 }.map(\.columns.lowerBound))
            for index in some {
                let cell = cells[index]
                group.inRows[cell.row] += 1
                taken[cell.row] += cell.columns.count
                if cell.isWhole { whole += 1; continue }
                for column in cell.columns { group.inColumns[column] += 1 }
                group.inner.formUnion(cell.columns.dropFirst())
            }
            // Those under a wide cell whose first column has a cell of its own are closed with it.
            for index in some where !cells[index].isWhole && cells[index].columns.count > 1 {
                let columns = cells[index].columns
                if group.own.contains(columns.lowerBound) { group.own.formUnion(columns.dropFirst()) }
            }
            group.widest = max(1, taken.max() ?? 1)
            group.tallest = max(1, (group.inColumns.max() ?? 0) + whole)
            // What takes the size that its column or its row has goes after the others that grow the same.
            func comes(_ one: Int, before other: Int) -> Bool {
                if !growths.isEmpty, growths[one] != growths[other] { return growths[one] < growths[other] }
                let isOneLast = !cells[one].unsized.isEmpty, isOtherLast = !cells[other].unsized.isEmpty
                return isOneLast != isOtherLast ? isOtherLast : false
            }
            for index in some.sorted(by: { comes($0, before: $1) || !comes($1, before: $0) && $0 < $1 }) {
                if let previous = group.turns.last?.last, !comes(previous, before: index) {
                    group.turns[group.turns.count - 1].append(index)
                } else {
                    group.turns.append([index])
                }
            }
            return group
        }
    }

    // MARK: The sizes

    /// How much of a length there is for each of the columns or of the rows while their cells are measured.
    private struct Room {
        /// `nil` when nobody proposed a length.
        private(set) var parts: [Double]?
        /// How many cells there are to measure in each one.
        private var waiting: [Int]
        private var isDone: [Bool]

        /// - Parameter most: Among how many the length is shared out.
        init(_ room: Double?, among most: Int, waiting: [Int]) {
            self.waiting = waiting
            isDone = waiting.map { $0 == 0 }
            parts = room.map { room in waiting.map { _ in room / Double(most) } }
        }

        /// Counts a measured cell, and says whether it was the last one of `index`.
        mutating func measured(_ index: Int) -> Bool {
            waiting[index] -= 1
            return waiting[index] == 0
        }

        /// Ends with one that keeps all of its part.
        mutating func finish(_ index: Int) { isDone[index] = true }

        /// Ends with one that takes `length`, and shares out what it leaves of its part.
        /// - Parameter wide: What is over it and over others, with how much more it needs than they have. What is left is
        ///   kept for each of those others, as much as it needs at least, and the rest pay for it.
        mutating func finish(_ index: Int, taking length: Double, under wide: [(range: Range<Int>, lacking: Double)] = []) {
            finish(index)
            let count = isDone.count { !$0 }
            guard var parts, count > 0, parts[index].isFinite, length.isFinite else { return }
            let left = parts[index] - length
            var kept = parts.map { _ in 0.0 }
            for (range, lacking) in wide {
                for other in range { kept[other] = max(kept[other], left, lacking) }
            }
            let most = kept.max() ?? 0
            for other in parts.indices where !isDone[other] { parts[other] += kept[other] + (left - most) / Double(count) }
            parts[index] = length
            self.parts = parts
        }
    }

    /// The length of the columns `range`, with the gaps between them.
    private func length(_ range: Range<Int>, of widths: [Double]) -> Double {
        guard !range.isEmpty else { return 0 }
        return widths[range].reduce(0, +) + columnGaps[range.lowerBound..<range.upperBound - 1].reduce(0, +)
    }

    /// Makes columns wider: those without a width, or all of them.
    private func widen(_ widths: inout [Double], _ columns: Range<Int>, by lacking: Double) {
        let empty = columns.filter { widths[$0] == 0 }
        let some = empty.isEmpty ? Array(columns) : empty
        for column in some { widths[column] += lacking / Double(some.count) }
    }

    /// The widths when what is over several columns has made them wider.
    /// - Parameter withWhole: Whether what is over all of them counts too, the rows on their own in the end.
    private func stretched(_ widths: [Double], by sizes: [LayoutSize?], withWhole: Bool = false) -> [Double] {
        var widths = widths, wide: [Int: (width: Double, end: Int)] = [:]
        for (cell, size) in zip(cells, sizes) where cell.isWhole ? withWhole && !cell.isRow : cell.columns.count > 1 {
            guard let size, size.width.isFinite else { continue }
            // Where a wide cell that was here before begins, all that it is over counts.
            var column = cell.columns.lowerBound, there = 0.0
            while column < cell.columns.upperBound {
                let end = wide[column]?.end ?? column + 1
                there += wide[column]?.width ?? widths[column]
                if end < cell.columns.upperBound { there += columnGaps[end - 1] }
                column = end
            }
            let lacking = size.width - there
            if size.width > wide[cell.columns.lowerBound]?.width ?? 0 {
                wide[cell.columns.lowerBound] = (max(size.width, there), max(column, cell.columns.upperBound))
            }
            guard lacking > 0 else { continue }
            widen(&widths, cell.columns, by: lacking)
        }
        guard withWhole, !widths.isEmpty else { return widths }
        let lacking = zip(cells, sizes).reduce(0) { $1.0.isRow ? max($0, $1.1?.width ?? 0) : $0 } - length(widths.indices, of: widths)
        if lacking > 0 { widen(&widths, widths.indices, by: lacking) }
        return widths
    }

    private func solve(_ proposal: ProposedLayoutSize) -> Solution {
        if let last, last.proposal == proposal { return last.solution }
        let columns = 0..<columnAlignments.count
        let gapsAcross = columnGaps.reduce(0, +), gapsDown = rowGaps.reduce(0, +)
        var widths = columns.map { _ in 0.0 }, heights = rowAlignments.map { _ in 0.0 }
        /// The width of the widest row on its own.
        var widest = 0.0
        var offers = cells.map { _ in proposal }, sizes: [LayoutSize?] = cells.map { _ in nil }

        /// What a length leaves once `taken` is taken away.
        func rest(_ length: CGFloat?, _ taken: Double) -> Double? {
            length.map { $0.isFinite ? max(0, Double($0) - taken) : Double($0) }
        }

        /// A column or a row that is still empty in a grid asked for its ideal length has no length to offer.
        func own(_ length: Double, of room: CGFloat?) -> CGFloat? { room == nil && length == 0 ? nil : CGFloat(length) }

        var axes: Axis.Set = []
        if proposal.width != nil { axes.insert(.horizontal) }
        if proposal.height != nil { axes.insert(.vertical) }
        for group in groups(along: axes) {
            let wide = rest(proposal.width, max(length(columns, of: stretched(widths, by: sizes)), widest, gapsAcross))
            let tall = rest(proposal.height, heights.reduce(0, +) + gapsDown)
            var across = Room(wide, among: group.widest, waiting: group.inColumns)
            var down = Room(tall, among: group.tallest, waiting: group.inRows)
            for turn in group.turns {
                for index in turn {
                    let cell = cells[index]
                    let there = cell.isWhole ? max(length(columns, of: widths), widest) : length(cell.columns, of: widths)
                    var offer = ProposedLayoutSize(width: nil, height: nil)
                    if cell.unsized.contains(.horizontal) {
                        offer.width = own(there, of: proposal.width)
                    } else if cell.isWhole {
                        offer.width = wide.map { max(there, $0 + gapsAcross) }
                    } else if let parts = across.parts {
                        offer.width = max(there, length(cell.columns, of: parts.map { max(0, $0) }))
                    }
                    offer.height = cell.unsized.contains(.vertical) ? own(heights[cell.row], of: proposal.height)
                        : down.parts.map { max(heights[cell.row], $0[cell.row]) }
                    offers[index] = offer
                    sizes[index] = cell.node.size(offer)
                }
                for index in turn {
                    let cell = cells[index], size = sizes[index]!
                    heights[cell.row] = max(heights[cell.row], size.height)
                    if cell.isWhole { widest = max(widest, size.width) }
                    if !cell.isWhole, cell.columns.count == 1 {
                        widths[cell.columns.lowerBound] = max(widths[cell.columns.lowerBound], size.width)
                    }
                }
                let rows = turn.map { cells[$0].row }.filter { down.measured($0) }
                for row in rows.sorted() { down.finish(row, taking: heights[row]) }
                let done = turn.flatMap { cells[$0].isWhole ? 0..<0 : cells[$0].columns }.filter { across.measured($0) }
                for column in done.sorted() {
                    // Only the first column of a wide cell leaves something for the others.
                    if group.inner.contains(column) {
                        // One with nothing else in it stays open, and takes its part of what the others leave.
                        if group.own.contains(column) { across.finish(column) }
                        continue
                    }
                    var over: [(range: Range<Int>, lacking: Double)] = []
                    let lacking = widest - length(columns, of: stretched(widths, by: sizes))
                    if lacking > 0.001 { over.append((columns, lacking)) }
                    for (cell, size) in zip(cells, sizes) where !cell.isWhole && cell.columns.count > 1 && cell.columns.contains(column) {
                        guard let size, size.width.isFinite else { continue }
                        let lacking = size.width - length(cell.columns, of: widths)
                        if lacking > 0.001 { over.append((cell.columns, lacking)) }
                    }
                    across.finish(column, taking: widths[column], under: over)
                }
            }
        }

        widths = stretched(widths, by: sizes, withWhole: true)
        let total = max(length(columns, of: widths), widest)
        for (index, cell) in cells.enumerated() {
            let place = LayoutSize(width: cell.isWhole ? total : length(cell.columns, of: widths), height: heights[cell.row])
            let size = sizes[index]!
            if size.isClose(to: place) { continue }
            offers[index] = ProposedLayoutSize(place)
            // One that takes the size of its column or its row may do without the length that nobody proposed.
            guard !cell.unsized.isEmpty else { continue }
            let free = ProposedLayoutSize(
                width: proposal.width == nil && !cell.unsized.contains(.horizontal) ? nil : place.width,
                height: proposal.height == nil && !cell.unsized.contains(.vertical) ? nil : place.height)
            if cell.node.size(free).isClose(to: place) { offers[index] = free }
        }
        let solution = Solution(widths: widths, heights: heights,
                                size: LayoutSize(width: total, height: heights.reduce(0, +) + gapsDown), offers: offers)
        last = (proposal, solution)
        return solution
    }

    func size(_ proposal: ProposedLayoutSize) -> LayoutSize { solve(proposal).size }

    // MARK: The places

    /// Where the cells aligned with each other go in `length`: the block of all of them is placed as the alignment
    /// places a view, and may be longer.
    private func aligned(_ guide: GuideKey, _ cells: [(guide: Double, length: Double)], in length: Double) -> [Double] {
        /// Where the alignment puts the guide in a view without one.
        func usual(_ length: Double) -> Double {
            ViewDimensions(width: length, height: length)[guide]
        }
        let before = cells.map(\.guide).max() ?? 0
        let after = cells.map { $0.length - $0.guide }.max() ?? 0
        let start = usual(length) - usual(before + after)
        return cells.map { start + before - $0.guide }
    }

    /// The cells with where they go in `frame`.
    func place(in frame: LayoutRect, _ proposal: ProposedLayoutSize) -> [(node: LayoutEngineBox, rect: LayoutRect)] {
        let solution = solve(proposal)
        let sizes = zip(cells, solution.offers).map { $0.node.size($1) }
        var x = cells.map { _ in 0.0 }, y = x
        var starts = [0.0], tops = [0.0]
        for (width, gap) in zip(solution.widths, columnGaps) { starts.append(starts.last! + width + gap) }
        for (height, gap) in zip(solution.heights, rowGaps) { tops.append(tops.last! + height + gap) }

        func alignAcross(_ some: [Int], _ guide: GuideKey, from start: Double, width: Double) {
            let places = aligned(guide, some.map { (cells[$0].node.dimensions(sizes[$0])[guide], sizes[$0].width) }, in: width)
            for (index, place) in zip(some, places) { x[index] = start + place }
        }
        let free = cells.indices.filter { cells[$0].anchor == nil }
        for column in solution.widths.indices {
            alignAcross(free.filter { !cells[$0].isWhole && cells[$0].columns == column..<column + 1 },
                        columnAlignments[column].guide, from: starts[column], width: solution.widths[column])
        }
        for index in free where cells[index].isWhole || cells[index].columns.count > 1 {
            let cell = cells[index]
            let guide = cell.isRow ? alignment.horizontal : columnAlignments[cell.columns.lowerBound]
            alignAcross([index], guide.guide, from: cell.isWhole ? 0 : starts[cell.columns.lowerBound],
                        width: cell.isWhole ? solution.size.width : length(cell.columns, of: solution.widths))
        }
        for row in solution.heights.indices {
            let some = free.filter { cells[$0].row == row }, guide = rowAlignments[row].guide
            let places = aligned(guide, some.map { (cells[$0].node.dimensions(sizes[$0])[guide], sizes[$0].height) }, in: solution.heights[row])
            for (index, place) in zip(some, places) { y[index] = tops[row] + place }
        }
        for (index, cell) in cells.enumerated() {
            guard let anchor = cell.anchor else { continue }
            let width = cell.isWhole ? solution.size.width : length(cell.columns, of: solution.widths)
            x[index] = (cell.isWhole ? 0 : starts[cell.columns.lowerBound]) + (width - sizes[index].width) * Double(anchor.x)
            y[index] = tops[cell.row] + (solution.heights[cell.row] - sizes[index].height) * Double(anchor.y)
        }
        return cells.indices.map { index in
            (cells[index].node, LayoutRect(x: frame.origin.x + x[index], y: frame.origin.y + y[index],
                                           width: sizes[index].width, height: sizes[index].height))
        }
    }
}
