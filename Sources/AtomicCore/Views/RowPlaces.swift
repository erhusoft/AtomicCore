/// How long a row that is not there any more was, and the gap after it.
struct RowLength: Equatable {
    /// What was on offer across the line when it was that long.
    var breadth: Double
    var length: Double
    var gap: Double

    /// For a row that was never made.
    static let unknown = RowLength(breadth: -1, length: -1, gap: 0)

    func isKnown(for breadth: CGFloat?) -> Bool {
        guard length >= 0, let breadth else { return false }
        return abs(breadth - self.breadth) < 0.001
    }
}

/// Where each of several rows in a line begins, counted from the first one.
struct RowPlaces {
    private struct Run {
        /// The first of some rows as long as each other.
        let first: Int
        let start: Double
        let length: Double
        let gap: Double

        var step: Double { length + gap }
    }

    private var runs: [Run] = []
    private(set) var count = 0
    /// Where a row after them would begin.
    private(set) var end = 0.0

    init() {}

    init(count: Int, length: Double, gap: Double) {
        append(count, length: length, gap: gap)
    }

    mutating func append(_ count: Int, length: Double, gap: Double) {
        guard count > 0 else { return }
        if let last = runs.last, last.length == length, last.gap == gap {} else {
            runs.append(Run(first: self.count, start: end, length: length, gap: gap))
        }
        self.count += count
        end += (length + gap) * Double(count)
    }

    /// The gap after the last row, which `end` counts.
    var lastGap: Double { runs.last?.gap ?? 0 }

    /// The last run for which `isBefore` is true, or the first one.
    private func run(where isBefore: (Run) -> Bool) -> Run? {
        var low = 0, high = runs.count
        while low < high {
            let middle = (low + high) / 2
            if isBefore(runs[middle]) { low = middle + 1 } else { high = middle }
        }
        return runs.isEmpty ? nil : runs[max(0, low - 1)]
    }

    func start(of row: Int) -> Double {
        guard let run = run(where: { $0.first <= row }) else { return 0 }
        return run.start + Double(row - run.first) * run.step
    }

    func length(of row: Int) -> Double {
        run(where: { $0.first <= row })?.length ?? 0
    }

    /// The row at `place`, with how much of it and of its gap is before, from 0 to the number of rows.
    func position(at place: Double) -> Double {
        guard place > 0 else { return 0 }
        guard place < end, let run = run(where: { $0.start <= place }) else { return Double(count) }
        return run.step > 0 ? Double(run.first) + (place - run.start) / run.step : Double(run.first)
    }
}
