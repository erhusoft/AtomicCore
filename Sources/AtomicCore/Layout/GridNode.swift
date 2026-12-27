import Foundation
import AtomicGraph

/// How a grid shares out its room, as SwiftUI does [O: AtomicUI/Probes, `grids`, `random-grids`].
///
/// The cells are measured in turns: those of the most priority first, and among them those that can grow the least.
/// Each column is given an equal part of the proposed width that the columns do not take yet, and each row of the
/// height, and a cell is offered its part or what its lines already have, whichever is more. A column is as wide as
/// the widest cell over it alone; a cell over several columns does not widen them, but keeps aside what they lack.
/// When a column has no more cells to measure, it gives what it leaves of its part to the others. At the end, what is
/// kept aside widens the columns it is for, and a cell that does not have the size of its place is asked again for
/// exactly that place.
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
    private var last: (proposal: ProposedLayoutSize, solution: Solution)?

    init(rows: [LayoutEngineBox], rowSpacing: CGFloat?, columnSpacing: CGFloat?, alignment: Alignment) {
        self.alignment = alignment
        // A grid with only views on their own still has a column for them.
        let count = max(rows.isEmpty ? 0 : 1, rows.reduce(0) { max($0, $1.gridCells?.reduce(0) { $0 + $1.gridColumnSpan } ?? 0) })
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

    /// When a cell is measured: those of the most priority first, then those that can grow the least, then those
    /// that take the size of their column or their row in fewer of the proposed lengths. Cells with the same rank
    /// are measured with the same room.
    private struct Rank: Equatable {
        var priority: Double
        /// How much it can grow, and, where that has no end, what tells two of them apart.
        var growth: Double
        var growthWithoutEnd: Double
        var growthWithoutEnds: Double
        var sizedByTheGrid: Int

        init(of cell: Cell, along axes: Axis.Set) {
            priority = cell.node.priority
            let sized = cell.unsized.intersection(axes)
            sizedByTheGrid = (sized.contains(.horizontal) ? 1 : 0) + (sized.contains(.vertical) ? 1 : 0)
            let least = cell.node.size(ProposedLayoutSize(width: 0, height: 0))
            let most = cell.node.size(ProposedLayoutSize(width: .infinity, height: .infinity))
            if axes == [.horizontal, .vertical] {
                let leastOfBoth = least.width + least.height
                growth = most.width + most.height - leastOfBoth
                let lesser = min(most.width - least.width, most.height - least.height)
                growthWithoutEnd = growth.isFinite ? 0 : lesser
                growthWithoutEnds = !lesser.isFinite && !growth.isFinite ? -leastOfBoth : 0
            } else {
                let isWidth = axes == .horizontal
                let lowest = isWidth ? least.width : least.height
                growth = (isWidth ? most.width : most.height) - lowest
                growthWithoutEnd = growth.isFinite ? 0 : -lowest
                growthWithoutEnds = 0
            }
        }

        func comes(before other: Rank) -> Bool {
            if priority != other.priority { return priority > other.priority }
            if growth != other.growth { return growth < other.growth }
            if growthWithoutEnd != other.growthWithoutEnd { return growthWithoutEnd < other.growthWithoutEnd }
            if growthWithoutEnds != other.growthWithoutEnds { return growthWithoutEnds < other.growthWithoutEnds }
            return sizedByTheGrid < other.sizedByTheGrid
        }
    }

    // MARK: The sizes

    /// A column or a row while the cells are measured.
    private struct Line {
        /// The gap before it.
        var gap: Double
        var size = 0.0
        /// How much of the proposed length it has while the cells of one priority are measured.
        var room = 0.0
        /// How many lines the cells of that priority that are not measured take in the other direction.
        var crossing = 0
        /// How many of those cells it has.
        var waiting = 0
    }

    /// What a cell over several lines needs beyond what they have, kept aside until it is given to them at the end.
    private struct Reserve {
        var range: Range<Int>
        var amount: Double
    }

    /// The columns or the rows, with what is kept aside for the cells that are over several of them.
    private struct Lines {
        var all: [Line]
        var reserves: [Reserve] = []

        init(gaps: [Double], count: Int) {
            all = (0..<count).map { Line(gap: $0 == 0 ? 0 : gaps[$0 - 1]) }
        }

        /// The length of `range`, with the gaps between. Over no line, it is that of the line where it is.
        func length(_ range: Range<Int>) -> Double {
            guard let first = range.first else { return all.indices.contains(range.lowerBound) ? all[range.lowerBound].size : 0 }
            return range.dropFirst().reduce(all[first].size) { $0 + all[$1].gap + all[$1].size }
        }

        /// Makes room for something of `size` over `range`. A line grows to fit what is over it alone, and that pays
        /// for what was kept aside for it; what is over several only keeps aside what they lack.
        mutating func fit(_ size: Double, over range: Range<Int>) {
            if range.count == 1, let first = range.first {
                guard all[first].size < size else { return }
                var more = size - all[first].size
                all[first].size = size
                var index = 0
                while index < reserves.count {
                    guard reserves[index].range.contains(first) else { index += 1; continue }
                    if more < reserves[index].amount {
                        reserves[index].amount -= more
                        return
                    }
                    more -= reserves[index].amount
                    reserves.remove(at: index)
                    if more <= 0 { return }
                }
                return
            }
            let there = length(range) + reserves.reduce(0) { $1.range.overlaps(range) ? $0 + $1.amount : $0 }
            guard size > there else { return }
            if let index = reserves.firstIndex(where: { $0.range == range }) {
                reserves[index].amount += size - there
            } else {
                reserves.append(Reserve(range: range, amount: size - there))
            }
        }

        /// What is offered to a cell over `range`: what it has, or the room of those lines if that is more.
        func offer(over range: Range<Int>, of proposed: Double, withRoom: Bool) -> Double {
            guard proposed.isFinite else { return .infinity }
            // What is kept aside for a cell over no line counts for those over the line where it is.
            let there = length(range) + reserves.reduce(0) {
                range.lowerBound <= $1.range.lowerBound && $1.range.upperBound <= range.upperBound ? $0 + $1.amount : $0
            }
            guard withRoom, let first = range.first else { return there }
            let room = range.dropFirst().reduce(all[first].room) { $0 + all[$1].gap + all[$1].room }
            return max(room, there)
        }

        /// Shares out `proposed` among `among` lines, after what the lines already take and what is kept aside.
        mutating func share(_ proposed: Double, among: Int) {
            let taken = all.reduce(0) { $0 + $1.gap + $1.size } + reserves.reduce(0) { $0 + $1.amount }
            let part = max(0, (proposed - taken) / Double(among))
            for index in all.indices { all[index].room = part }
        }

        /// Gives what a line that has no more cells to measure leaves of its room to the others that have: first to
        /// those under the same cell over several lines, then to all of them alike.
        mutating func finish(_ line: Int) {
            let open = all.count { $0.waiting != 0 }
            guard open > 0 else { return }
            var left = all[line].room - all[line].size
            all[line].room = all[line].size
            for reserve in reserves where reserve.range.contains(line) {
                let given = max(left, reserve.amount)
                for other in reserve.range where other != line && all[other].waiting != 0 { all[other].room += given }
                left -= given
            }
            for index in all.indices where all[index].waiting != 0 { all[index].room += left / Double(open) }
        }

        /// Gives what is still kept aside to the lines it is for: to those that are empty, or else to all of them.
        mutating func settle() {
            for reserve in reserves {
                let empty = reserve.range.filter { all[$0].size == 0 }
                let some = empty.isEmpty ? Array(reserve.range) : empty
                for index in some { all[index].size += reserve.amount / Double(some.count) }
            }
            reserves = []
        }

        mutating func endPriority() {
            for index in all.indices {
                all[index].room = 0
                all[index].crossing = 0
                all[index].waiting = 0
            }
        }
    }

    /// The length of the columns `range`, with the gaps between them.
    private func length(_ range: Range<Int>, of widths: [Double]) -> Double {
        guard !range.isEmpty else { return widths.indices.contains(range.lowerBound) ? widths[range.lowerBound] : 0 }
        return widths[range].reduce(0, +) + columnGaps[range.lowerBound..<range.upperBound - 1].reduce(0, +)
    }

    private func solve(_ proposal: ProposedLayoutSize) -> Solution {
        if let last, last.proposal == proposal { return last.solution }
        let columnCount = columnAlignments.count, rowCount = rowAlignments.count
        var columns = Lines(gaps: columnGaps, count: columnCount), rows = Lines(gaps: rowGaps, count: rowCount)
        var offers: [ProposedLayoutSize?] = cells.map { _ in nil }, sizes: [LayoutSize?] = cells.map { _ in nil }

        func measure(_ index: Int, _ offer: ProposedLayoutSize) {
            let cell = cells[index]
            if offers[index] != offer || sizes[index] == nil {
                offers[index] = offer
                sizes[index] = cell.node.size(offer)
            }
            columns.fit(sizes[index]!.width, over: cell.columns)
            rows.fit(sizes[index]!.height, over: cell.row..<cell.row + 1)
        }

        if proposal.width == nil && proposal.height == nil {
            for index in cells.indices { measure(index, proposal) }
        } else {
            var axes: Axis.Set = []
            if proposal.width != nil { axes.insert(.horizontal) }
            if proposal.height != nil { axes.insert(.vertical) }
            let ranks = cells.map { Rank(of: $0, along: axes) }
            let order = cells.indices.sorted { ranks[$0].comes(before: ranks[$1]) || !ranks[$1].comes(before: ranks[$0]) && $0 < $1 }
            var start = 0
            while start < order.count {
                let priority = ranks[order[start]].priority
                let end = order[start...].firstIndex { ranks[$0].priority != priority } ?? order.count
                let group = order[start..<end]
                for index in group {
                    let cell = cells[index]
                    for column in cell.columns {
                        columns.all[column].crossing += 1
                        if cell.columns.count != columnCount { columns.all[column].waiting += 1 }
                    }
                    rows.all[cell.row].crossing += cell.columns.count
                    if rowCount != 1 { rows.all[cell.row].waiting += 1 }
                }
                if let width = proposal.width { columns.share(Double(width), among: rows.all.map(\.crossing).max() ?? 0) }
                if let height = proposal.height { rows.share(Double(height), among: columns.all.map(\.crossing).max() ?? 0) }
                // Those measured before give what they leave once a cell of another rank comes.
                var measured = group.startIndex
                for place in group.indices {
                    let index = order[place]
                    if measured < place, ranks[order[measured]] != ranks[index] {
                        for done in order[measured..<place] {
                            let cell = cells[done], first = cell.columns.lowerBound
                            for column in cell.columns { columns.all[column].crossing -= 1 }
                            // As SwiftUI, a cell over no column counts out the one where it is, as if it were in it.
                            if cell.columns.count != columnCount, columns.all.indices.contains(first) {
                                columns.all[first].waiting -= 1
                                if columns.all[first].waiting == 0 { columns.finish(first) }
                            }
                            rows.all[cell.row].crossing -= cell.columns.count
                            if rowCount != 1 {
                                rows.all[cell.row].waiting -= 1
                                if rows.all[cell.row].waiting == 0 { rows.finish(cell.row) }
                            }
                        }
                        measured = place
                    }
                    let cell = cells[index]
                    let width = proposal.width.map {
                        CGFloat(columns.offer(over: cell.columns, of: Double($0), withRoom: !cell.unsized.contains(.horizontal)))
                    }
                    let height = proposal.height.map {
                        CGFloat(rows.offer(over: cell.row..<cell.row + 1, of: Double($0), withRoom: !cell.unsized.contains(.vertical)))
                    }
                    measure(index, ProposedLayoutSize(width: width, height: height))
                }
                columns.endPriority()
                rows.endPriority()
                start = end
            }
        }

        columns.settle()
        rows.settle()
        // A cell that does not have the size of its place is measured again for exactly that place.
        for (index, cell) in cells.enumerated() {
            let place = LayoutSize(width: columns.length(cell.columns), height: rows.length(cell.row..<cell.row + 1))
            guard sizes[index] != place else { continue }
            offers[index] = ProposedLayoutSize(place)
        }
        let widths = columns.all.map(\.size), heights = rows.all.map(\.size)
        let solution = Solution(widths: widths, heights: heights,
                                size: LayoutSize(width: columns.length(0..<columnCount), height: rows.length(0..<rowCount)),
                                offers: offers.map { $0 ?? proposal })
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
        // One over no column is not aligned: it is where its column and its row begin.
        let free = cells.indices.filter { cells[$0].anchor == nil && (cells[$0].isWhole || !cells[$0].columns.isEmpty) }
        for (index, cell) in cells.enumerated() where !cell.isWhole && cell.columns.isEmpty {
            x[index] = cell.columns.lowerBound < starts.count ? starts[cell.columns.lowerBound] : solution.size.width
            y[index] = tops[cell.row]
        }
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
            let start = cell.isWhole ? 0 : cell.columns.lowerBound < starts.count ? starts[cell.columns.lowerBound] : solution.size.width
            x[index] = start + (width - sizes[index].width) * Double(anchor.x)
            y[index] = tops[cell.row] + (solution.heights[cell.row] - sizes[index].height) * Double(anchor.y)
        }
        return cells.indices.map { index in
            (cells[index].node, LayoutRect(x: frame.origin.x + x[index], y: frame.origin.y + y[index],
                                           width: sizes[index].width, height: sizes[index].height))
        }
    }
}
