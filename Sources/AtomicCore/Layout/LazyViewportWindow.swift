import AtomicGraph

/// Tracks the last placed line window and accumulated line-length/gap averages for a lazy stack or grid inside a
/// scroll view, matching SwiftUI's `LazyStack` placement cache and `resolveIndexAndPosition`
/// [O: AtomicUI/Probes, `lazy-grids`].
///
/// SwiftUI forgets the exact heights of released rows and retains only the last placed visible window plus a weighted
/// multiset of observed line lengths and inter-line gaps. Small forward scrolls (`< 2 * viewport`) and small backward
/// scrolls (`< 3 * viewport`) step from the last placed window; larger jumps estimate the starting line with
/// `Int(clamp(targetMin / contentLength, 0, 1) * totalLines + 0.5)` and place it at `startLine * averageStep`, leaving
/// any skipped leading lines unmaterialized until a subsequent scroll steps back over them.
final class LazyViewportWindow {
    struct PlacedWindow {
        var firstLine: Int
        var lastLine: Int
        var firstPos: Double
        var lastPos: Double
    }

    struct Resolution {
        var startLine: Int
        var startPos: Double
        /// First line index walked during this pass for estimation cache recording (matches SwiftUI's forward walk
        /// starting from `previous.firstLine` on overlap or `previous.lastLine` on forward step).
        var walkStartLine: Int
        /// True when placement matches exact cumulative layout from line 0 (no active jump shift or skipped prefix).
        var exactFromZero: Bool
        /// True when this draw is at the same scroll offset as the previous draw (e.g. async row materialization).
        var sameOffset: Bool
        /// True when this resolution came from a large jump (Case 3) rather than incremental stepping.
        var wasJump: Bool
    }

    private var lastBreadth: Double?
    private var lastTrackCount = 0
    private var lengths: [Double: Int] = [:]
    private var spacings: [Double: Int] = [:]
    private var placed: PlacedWindow?
    private var isShifted = false
    private var lastTargetMin: Double?
    private var recordedAtTargetMin = false
    private var lastResolutionWasJump = false
    /// Tracks whether `lastPlaced` was updated on a draw with a valid scroll viewport.
    private var hasSeeded = false
    private let revision: Attribute<UInt64>?
    private weak var host: GraphHost?

    init(in owner: Subgraph? = nil, host: GraphHost? = nil) {
        self.revision = owner.map { $0.apply { Attribute(value: 0 as UInt64) } }
        self.host = host
    }

    func readRevision() { _ = revision?.value }

    /// What is learned of the lines at one breadth.
    private struct Learned {
        var lengths: [Double: Int] = [:]
        var spacings: [Double: Int] = [:]
        var placed: PlacedWindow?
        var isShifted = false
        var lastTargetMin: Double?
        var recordedAtTargetMin = false
        var lastResolutionWasJump = false
        var hasSeeded = false
    }

    private var learned: Learned {
        get {
            Learned(lengths: lengths, spacings: spacings, placed: placed, isShifted: isShifted, lastTargetMin: lastTargetMin,
                    recordedAtTargetMin: recordedAtTargetMin, lastResolutionWasJump: lastResolutionWasJump,
                    hasSeeded: hasSeeded)
        }
        set {
            lengths = newValue.lengths
            spacings = newValue.spacings
            placed = newValue.placed
            isShifted = newValue.isShifted
            lastTargetMin = newValue.lastTargetMin
            recordedAtTargetMin = newValue.recordedAtTargetMin
            lastResolutionWasJump = newValue.lastResolutionWasJump
            hasSeeded = newValue.hasSeeded
        }
    }

    /// What was learned at the breadth before this one. A scroll view whose bar takes room of its own measures what it
    /// scrolls with the bar and without it in each pass: forgetting at each measure what the other one learned would
    /// have each pass learn it again and ask for one more, for ever.
    private var before: (breadth: Double, trackCount: Int, learned: Learned)?

    /// Starts again, when the available breadth or track count changes, from what is known at the new one: nothing,
    /// unless it is the breadth of just before.
    func resetIfGeometryChanged(breadth: Double, trackCount: Int) {
        let breadthChanged = lastBreadth.map { $0 > 0 && breadth > 0 && abs($0 - breadth) > 1e-4 } ?? false
        if breadthChanged || (lastTrackCount != 0 && lastTrackCount != trackCount) {
            let current = learned
            if let before, abs(before.breadth - breadth) <= 1e-4, before.trackCount == trackCount {
                learned = before.learned
            } else {
                learned = Learned()
            }
            before = lastBreadth.map { ($0, lastTrackCount, current) }
        }
        lastBreadth = breadth
        lastTrackCount = trackCount
    }

    /// Seeds the estimation cache once before the first placement, mirroring SwiftUI's initial `measureEstimates`.
    func seedIfEmpty(lengths initialLengths: [Double], spacings initialSpacings: [Double]) {
        guard !hasSeeded, lengths.isEmpty, !initialLengths.isEmpty else { return }
        hasSeeded = true
        for value in initialLengths { lengths[value, default: 0] += 1 }
        for value in initialSpacings { spacings[value, default: 0] += 1 }
    }

    /// Current weighted average line length, or `nil` when no lines have been recorded yet.
    var averageLength: Double? { Self.weightedAverage(of: lengths) }

    /// Current weighted average inter-line gap, or `nil` when no gaps have been recorded yet.
    var averageSpacing: Double? { Self.weightedAverage(of: spacings) }

    /// Whether the cached averages correspond to `breadth`.
    func matches(breadth: CGFloat?) -> Bool {
        guard let lastBreadth, let breadth, lastBreadth > 0, breadth > 0 else { return true }
        return abs(lastBreadth - Double(breadth)) <= 1e-4
    }

    /// Resolves where to begin placing lines for the viewport `[targetMin, targetMax]` of length `viewportLength`.
    func resolve(
        breadth: Double,
        trackCount: Int,
        targetMin: Double,
        targetMax: Double,
        viewportLength: Double,
        contentLength: Double,
        totalLines: Int,
        lineLength: (Int) -> Double,
        gapAfter: (Int) -> Double
    ) -> Resolution {
        resetIfGeometryChanged(breadth: breadth, trackCount: trackCount)
        guard viewportLength > 0, totalLines > 0, let previous = placed else {
            return Resolution(
                startLine: 0, startPos: 0, walkStartLine: 0, exactFromZero: true, sameOffset: false, wasJump: false)
        }
        let sameOffset = lastTargetMin.map { abs($0 - targetMin) < 1e-4 } ?? false
        if sameOffset {
            if !isShifted {
                return Resolution(
                    startLine: 0, startPos: 0, walkStartLine: previous.firstLine,
                    exactFromZero: true, sameOffset: true, wasJump: false)
            }
            if recordedAtTargetMin || lastResolutionWasJump {
                return Resolution(
                    startLine: previous.firstLine,
                    startPos: previous.firstPos,
                    walkStartLine: previous.firstLine,
                    exactFromZero: false,
                    sameOffset: true,
                    wasJump: lastResolutionWasJump
                )
            }
        }

        // Case 1: Overlap or forward step within `2 * viewportLength` of the previous window.
        if targetMin >= previous.firstPos - 1e-4, targetMin <= previous.lastPos + 2 * viewportLength {
            let walkStart = targetMin >= previous.lastPos - 1e-4 ? previous.lastLine : previous.firstLine
            if !isShifted {
                return Resolution(
                    startLine: 0, startPos: 0, walkStartLine: walkStart,
                    exactFromZero: true, sameOffset: sameOffset, wasJump: false)
            }
            var line = previous.firstLine
            var pos = previous.firstPos
            while line < totalLines - 1 {
                let end = pos + lineLength(line)
                if end > targetMin - 1e-4 { break }
                pos = end + gapAfter(line)
                line += 1
            }
            if pos + lineLength(line) <= targetMin + 1e-4 {
                // Content grew past the shifted tail (e.g. average updated at the bottom): align tail to contentLength.
                var backLine = totalLines
                var backPos = contentLength
                while backLine > 0, backPos > targetMin + 1e-4 {
                    backLine -= 1
                    backPos -= lineLength(backLine) + (backLine < totalLines - 1 ? gapAfter(backLine) : 0)
                }
                return Resolution(
                    startLine: backLine, startPos: backPos, walkStartLine: walkStart,
                    exactFromZero: false, sameOffset: sameOffset, wasJump: false)
            }
            return Resolution(
                startLine: line, startPos: pos, walkStartLine: walkStart,
                exactFromZero: false, sameOffset: sameOffset, wasJump: false)
        }

        // Case 2: Backward step within `3 * viewportLength` of the previous window (`measureBackwards`).
        if targetMin < previous.firstPos, previous.firstPos - targetMin < 3 * viewportLength {
            if !isShifted {
                return Resolution(
                    startLine: 0, startPos: 0, walkStartLine: 0,
                    exactFromZero: true, sameOffset: sameOffset, wasJump: false)
            }
            var line = previous.firstLine
            var pos = previous.firstPos
            while line > 0, pos > targetMin + 1e-4 {
                line -= 1
                pos -= gapAfter(line) + lineLength(line)
            }
            if line == 0 {
                isShifted = false
                return Resolution(
                    startLine: 0, startPos: 0, walkStartLine: 0,
                    exactFromZero: true, sameOffset: sameOffset, wasJump: false)
            }
            return Resolution(
                startLine: line, startPos: pos, walkStartLine: line,
                exactFromZero: false, sameOffset: sameOffset, wasJump: false)
        }

        // Case 3: Large jump (`>= 3 * viewportLength` backward or `>= 2 * viewportLength` forward).
        let fraction = contentLength > 0 ? min(max(targetMin / contentLength, 0), 1) : 0
        let rawLine = Int(fraction * Double(totalLines) + 0.5)
        let startLine = min(max(0, totalLines - 1), max(0, rawLine))
        if startLine == 0 {
            isShifted = false
            return Resolution(
                startLine: 0, startPos: 0, walkStartLine: 0,
                exactFromZero: true, sameOffset: sameOffset, wasJump: false)
        }
        let avgLen = averageLength ?? 32.0
        let avgGap = averageSpacing ?? 0.0
        let avgStep = avgLen + avgGap
        if Double(totalLines) * avgStep <= targetMin + 1e-4 {
            // Estimated tail would end above the viewport (e.g. prefetched top rows taller than average at bottom jump).
            var backLine = totalLines
            var backPos = contentLength
            while backLine > 0, backPos > targetMin + 1e-4 {
                backLine -= 1
                backPos -= lineLength(backLine) + (backLine < totalLines - 1 ? gapAfter(backLine) : 0)
            }
            isShifted = true
            return Resolution(
                startLine: backLine, startPos: backPos, walkStartLine: backLine,
                exactFromZero: false, sameOffset: sameOffset, wasJump: true)
        }
        let startPos = Double(startLine) * avgStep
        isShifted = true
        return Resolution(
            startLine: startLine, startPos: startPos, walkStartLine: startLine,
            exactFromZero: false, sameOffset: sameOffset, wasJump: true)
    }

    /// Updates the remembered placed window and merges visible line lengths/gaps once all visible lines at this scroll
    /// offset are materialized.
    func record(
        targetMin: Double,
        sameOffset: Bool,
        wasJump: Bool,
        allVisibleMade: Bool,
        window: PlacedWindow?,
        observedLengths: [Double],
        observedSpacings: [Double],
        scroll: LazyScroll? = nil
    ) {
        if let window, allVisibleMade || placed == nil || wasJump {
            placed = window
            if window.firstLine == 0, abs(window.firstPos) < 1e-4 { isShifted = false }
        }
        if !sameOffset {
            lastTargetMin = targetMin
            recordedAtTargetMin = false
            lastResolutionWasJump = wasJump
        }
        guard allVisibleMade, !recordedAtTargetMin else { return }
        recordedAtTargetMin = true
        let previousLength = averageLength
        let previousSpacing = averageSpacing
        for value in observedLengths { lengths[value, default: 0] += 1 }
        for value in observedSpacings { spacings[value, default: 0] += 1 }
        let lengthChanged = switch (previousLength, averageLength) {
        case let (old?, new?): abs(old - new) > 1e-3
        case (nil, .some): true
        default: false
        }
        let spacingChanged = switch (previousSpacing, averageSpacing) {
        case let (old?, new?): abs(old - new) > 1e-3
        case (nil, .some): true
        default: false
        }
        if (lengthChanged || spacingChanged), let revision, let host {
            let weakRevision = WeakAttribute(revision)
            host.enqueueViewportUpdate { [weak scroll] _ in
                weakRevision.attribute?.value &+= 1
                scroll?.noteEstimateChanged()
            }
        }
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
