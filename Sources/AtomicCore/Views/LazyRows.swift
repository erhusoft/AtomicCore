import AtomicGraph

/// The rows of a `ForEach` in a lazy stack or grid inside a scroll view. Only those near what the scroll view shows are
/// made; the others take the room that the ones already made take on average.
///
/// A row that is far from what is shown is released, and only how long it was is kept, along with what its views have to
/// remember, such as a state that changed, for the row that takes its place. One with something that cannot be given to
/// another, such as a view of the platform, sleeps instead: it is there while its element is, but nothing in it is
/// evaluated until it is needed again.
final class LazyRows {
    /// A row to be released.
    struct Released {
        let position: Int
        /// What was on offer across the line.
        let breadth: Double
        /// The gap after the row.
        let gap: Double
    }

    /// Changes when the elements do, so that the position of a row means something else.
    fileprivate(set) var generation = 0
    fileprivate var makeRows: (Range<Int>) -> Void = { _ in }
    fileprivate var releaseRows: ([Released], _ focused: UInt64?) -> Void = { _, _ in }
    fileprivate var findRow: (AnyHashable, Range<Int>) -> Int? = { _, _ in nil }
    /// The rows that are far and are not released, because one of their views has the keyboard.
    fileprivate var kept: Set<Int> = []
    /// The rows with what is around each of them, by position, when there is something.
    fileprivate var modified: [Int: Weak] = [:]
    fileprivate struct Weak { weak var node: LayoutEngineBox? }
    /// How many of the first rows are never released: they say how long the others may be, and how far apart.
    var leading = 1
    /// Whether the initially visible rows have not yet been requested from the viewport, so lifecycle events wait
    /// until they are materialized in the same pass as row 0 [O: AtomicUI/Probes, `lifecycle`].
    var needsInitialRows = true

    /// Makes the rows at `positions`.
    func make(_ positions: Range<Int>) { makeRows(positions) }

    /// Releases `rows`, or has them sleep. The one with `focused`, which is what has the keyboard, stays.
    func release(_ rows: [Released], focused: UInt64?) { releaseRows(rows, focused) }

    /// Whether the row at `position`, which is far, may be released.
    func mayRelease(_ position: Int) -> Bool { position >= leading && !kept.contains(position) }

    /// Hears that the row at `position` is near.
    func isNear(_ position: Int) { if !kept.isEmpty { kept.remove(position) } }

    /// The position, among `positions`, of the row that `scrollTo` knows as `id`.
    func position(of id: AnyHashable, in positions: Range<Int>) -> Int? { findRow(id, positions) }
}

/// The part of some `LazyRows` that a node stands for: a row that is made, or several in a row that are not.
struct LazyRowSpan {
    let rows: LazyRows
    let positions: Range<Int>
    /// How long the rows are, when they are not made.
    fileprivate(set) var unmade: UnmadeRows?

    var isMade: Bool { unmade == nil }

    /// The one at `offset`.
    func row(_ offset: Int) -> LazyRowSpan {
        let position = positions.lowerBound + offset
        return LazyRowSpan(rows: rows, positions: position..<(position + 1), unmade: unmade)
    }

    /// How long the row at `offset`, which is not made, was with `breadth` on offer, if it is known.
    func knownLength(of offset: Int, breadth: Double) -> Double? { unmade?.knownLength(of: offset, breadth: breadth) }
}

/// A view that says which one it is, for `scrollTo` to find it before it is made.
protocol _ExplicitlyIdentified {
    var _explicitID: AnyHashable { get }
}

extension _IdentifiedContent: _ExplicitlyIdentified {
    var _explicitID: AnyHashable { AnyHashable(identifier) }
}

extension ModifiedContent: _ExplicitlyIdentified where Content: _ExplicitlyIdentified {
    var _explicitID: AnyHashable { content._explicitID }
}

/// Which rows of a lazy `ForEach` are made.
final class MadeRows<ID: Hashable>: Remembering {
    var ids: Set<ID> = []
    /// Those that were made and sleep now.
    var asleep: Set<ID> = []
    var lastIDs: [ID] = []
    /// What each row remembers, made or asleep.
    private var memories: [ID: RowMemory] = [:]
    /// What the ones that were released remembered.
    private var kept: [ID: [KeptThing]] = [:]
    /// The last ones to be released.
    private var leaving: Set<ID> = []
    /// How long the ones that were released are, by their position among `measured`; empty when there are none.
    var lengths: [RowLength] = []
    /// All the elements, as last arranged.
    var measured: [ID] = []
    /// Where each of the rows of the container goes among all of them.
    var positions: [Int] = []
    var container: DynamicContainer<ID>?
    var revision: UInt64 = 0

    /// - Parameter before: The ones there were when the row that these are in was there before.
    init(before: MadeRows<ID>?) {
        guard let before else { return }
        kept = before.kept
        lengths = before.lengths
        measured = before.measured
    }

    /// The scope of the row of `id`, which is made in `subgraph`.
    func scope(for id: ID, subgraph: Subgraph) -> RowScope {
        let memory = RowMemory()
        memories[id] = memory
        return RowScope(memory, subgraph: subgraph, before: kept.removeValue(forKey: id) ?? [])
    }

    /// Whether the row of `id` has something that would be lost without it.
    func needsRow(_ id: ID) -> Bool { memories[id]?.needsRow ?? true }

    /// Keeps what the rows of `ids` remember, before they are released.
    func leave(_ ids: Set<ID>) {
        // By now nobody has what the last ones left, but for what has a use for it.
        for id in leaving {
            kept[id]?.removeAll { $0.thing == nil }
            if kept[id]?.isEmpty == true { kept[id] = nil }
        }
        leaving = ids
        for id in ids {
            guard let things = memories[id]?.leave(), !things.isEmpty else { continue }
            kept[id] = things
        }
    }

    /// Forgets the rows that are not made nor asleep, and all there is of the elements that are gone.
    func settle(_ elements: [ID]?) {
        if memories.count > ids.count + asleep.count {
            memories = memories.filter { ids.contains($0.key) || asleep.contains($0.key) }
        }
        if let elements, !kept.isEmpty {
            let there = Set(elements)
            kept = kept.filter { there.contains($0.key) }
        }
    }

    // A lazy stack in a row of another one.

    var remembersSomething: Bool {
        kept.values.contains { $0.contains { $0.kept != nil } } || memories.values.contains { $0.remembersSomething }
    }

    var needsItsRow: Bool { memories.values.contains { $0.needsRow } }

    func leaveRow() {
        leave(Set(memories.keys))
        memories = [:]
        container = nil
    }
}

/// Makes or wakes the rows that were asked for and releases the others.
private struct LazyRowsRule<ID: Hashable>: Rule {
    let ids: () -> [ID]
    let revision: Attribute<UInt64>
    let made: MadeRows<ID>

    var value: UInt64 {
        _ = revision.value
        let ids = ids()
        var kept: [ID] = []
        var positions: [Int] = []
        for (position, id) in ids.enumerated() where made.ids.contains(id) {
            kept.append(id)
            positions.append(position)
        }
        // The first one says how long the others may be.
        if kept.isEmpty, let first = ids.first {
            kept = [first]
            positions = [0]
        }
        made.ids = Set(kept)
        made.asleep.subtract(kept)
        made.positions = positions
        made.container?.update(ids: kept) { made.asleep.contains($0) ? .deferred : .immediate }
        if made.lastIDs != ids {
            made.lastIDs = ids
            if !made.asleep.isEmpty {
                let gone = made.asleep.subtracting(ids)
                for id in gone { made.container?.finishRemoval(id) }
                made.asleep.subtract(gone)
            }
            made.settle(ids)
        } else {
            made.settle(nil)
        }
        made.revision &+= 1
        return made.revision
    }
}

/// The outputs of a lazy `ForEach`.
/// - Parameters:
///   - ids: Reads the identities of the elements, in order.
///   - explicitID: The identity that the content of an element gives itself.
///   - makeContainer: Makes the container of the rows.
func makeLazyRowOutputs<ID: Hashable>(
    ids: @escaping () -> [ID],
    explicitID: ((ID) -> AnyHashable?)?,
    arrangement: StackArrangement,
    inputs: ViewInputs,
    makeContainer: (MadeRows<ID>) -> DynamicContainer<ID>
) -> ViewOutputs {
    let owner = inputs.owner
    let place = inputs.rowScope?.next()
    let made = MadeRows<ID>(before: place?.before(0) as? MadeRows<ID>)
    place?.add(made, order: 0)
    made.container = makeContainer(made)
    let revision = owner.apply { Attribute(value: 0 as UInt64) }
    let current = owner.apply { Attribute(LazyRowsRule(ids: ids, revision: revision, made: made)) }
    let weakRevision = WeakAttribute(revision)
    let lazyRows = LazyRows()
    let vertical = if case .row = arrangement { false } else { true }
    let container = inputs.modifiedContainer

    var outputs = makeNodeOutputs(in: owner) {
        _ = current.value
        let ids = ids()
        if ids != made.measured {
            if !made.lengths.isEmpty {
                // Each length goes with its element.
                var known: [ID: RowLength] = [:]
                for (id, length) in zip(made.measured, made.lengths) where length != .unknown { known[id] = length }
                made.lengths = ids.map { known[$0] ?? .unknown }
            }
            made.measured = ids
            lazyRows.generation += 1
            lazyRows.kept = []
        }
        lazyRows.makeRows = { positions in
            let positions = positions.clamped(to: ids.indices)
            let wanted = ids[positions]
            guard !made.ids.isSuperset(of: wanted), let revision = weakRevision.attribute else { return }
            made.ids.formUnion(wanted)
            revision.value += 1
        }
        lazyRows.findRow = { id, positions in
            let ids = ids[positions.clamped(to: ids.indices)]
            if let explicitID, let position = ids.firstIndex(where: { explicitID($0) == id }) { return position }
            return (id.base as? ID).flatMap { ids.firstIndex(of: $0) }
        }

        let rows = (made.container?.items ?? []).map { childEngine($0.outputs[LayoutOutputKey.self]) }
        let positions = made.positions
        lazyRows.releaseRows = { [weak lazyRows] released, focused in
            guard let lazyRows, let revision = weakRevision.attribute else { return }
            let engines = Dictionary(zip(positions, rows), uniquingKeysWith: { first, _ in first })
            var gone: Set<ID> = [], asleep: Set<ID> = []
            for row in released where ids.indices.contains(row.position) {
                let id = ids[row.position]
                guard let engine = lazyRows.modified[row.position]?.node ?? engines[row.position], made.ids.contains(id) else { continue }
                let size = engine.size(proposal(row.breadth, vertical: vertical))
                guard !engine.hasKeyboard(focused, size: size) else {
                    lazyRows.kept.insert(row.position)
                    continue
                }
                gone.insert(id)
                if made.needsRow(id) { asleep.insert(id) }
                if made.lengths.isEmpty { made.lengths = Array(repeating: .unknown, count: ids.count) }
                made.lengths[row.position] = RowLength(breadth: row.breadth, length: vertical ? size.height : size.width, gap: row.gap)
            }
            guard !gone.isEmpty else { return }
            made.leave(gone.subtracting(asleep))
            made.ids.subtract(gone)
            made.asleep.formUnion(asleep)
            revision.value += 1
        }
        lazyRows.modified = [:]

        /// The rows, and the room of those that are not made.
        func arrange(_ rows: [LayoutEngineBox]) -> LayoutEngineBox {
            let estimate = RowEstimate(rows, lengths: made.lengths, vertical: vertical)
            let own = rows.first?.spacing ?? NodeSpacing()
            let given: CGFloat? = switch arrangement {
            case .row(let spacing, _, _): spacing()
            case .column(let spacing, _): spacing()
            default: 0
            }
            let spacing = given.map { Double($0) } ?? own.distance(to: own, horizontal: !vertical)
            var children: [LayoutEngineBox] = []
            var next = 0
            func leaveOut(until end: Int) {
                guard end > next else { return }
                let unmade = UnmadeRows(lengths: made.lengths.isEmpty ? [] : Array(made.lengths[next..<end]), count: end - next,
                                        estimate: estimate, spacing: spacing, isSpacingGiven: given != nil)
                let room = unmadeRows(LazyRowSpan(rows: lazyRows, positions: next..<end, unmade: unmade), vertical: vertical)
                room.spacingSource = rows.first.map { .node($0, keeping: .all) } ?? .standard
                if let first = rows.first { room.inheritMarks(from: first) }
                children.append(room)
            }
            for (position, row) in zip(positions, rows) {
                leaveOut(until: position)
                row.lazyRows = LazyRowSpan(rows: lazyRows, positions: position..<(position + 1))
                children.append(row)
                next = position + 1
            }
            leaveOut(until: ids.count)
            let node = StackNode.engine(children: children, arrangement: arrangement)
            node.parts = ContainerParts(container: 0, modified: container, views: children, isLine: node.isLine) { views in
                // Each row has something more around it now, and those that are not made will.
                let rows = zip(children, views).filter { $0.0.lazyRows?.isMade == true }.map(\.1)
                lazyRows.modified = Dictionary(zip(positions, rows.map { LazyRows.Weak(node: $0) }), uniquingKeysWith: { first, _ in first })
                return arrange(rows)
            }
            return node
        }
        return arrange(rows)
    }
    outputs[PreferenceOutputKey.self] = makeCombinedPreferences(in: owner) {
        _ = current.value
        return (made.container?.items ?? []).map { $0.outputs[PreferenceOutputKey.self] }
    }
    return outputs
}

private func proposal(_ breadth: CGFloat?, vertical: Bool) -> ProposedLayoutSize {
    vertical ? ProposedLayoutSize(width: breadth, height: nil) : ProposedLayoutSize(width: nil, height: breadth)
}

/// How long a row that was never made may be: the average of those that are, or were.
final class RowEstimate {
    private let rows: [LayoutEngineBox]
    private let lengths: [RowLength]
    private let vertical: Bool
    private var known: [CGFloat?: Double] = [:]

    init(_ rows: [LayoutEngineBox], lengths: [RowLength], vertical: Bool) {
        self.rows = rows
        self.lengths = lengths
        self.vertical = vertical
    }

    /// The length for `breadth` across the line.
    func length(_ breadth: CGFloat?) -> Double {
        if let length = known[breadth] { return length }
        let proposal = proposal(breadth, vertical: vertical)
        var total = rows.reduce(0.0) { $0 + (vertical ? $1.size(proposal).height : $1.size(proposal).width) }
        var count = rows.count
        for row in lengths where row.isKnown(for: breadth) {
            total += row.length
            count += 1
        }
        let length = count == 0 ? 0 : total / Double(count)
        known[breadth] = length
        return length
    }
}

/// How long some rows in a row that are not made are. Of those that were released it is known.
final class UnmadeRows {
    private let lengths: [RowLength]
    private let count: Int
    private let estimate: RowEstimate
    private let spacing: Double
    private let isSpacingGiven: Bool
    private var known: [CGFloat?: RowPlaces] = [:]

    init(lengths: [RowLength], count: Int, estimate: RowEstimate, spacing: Double, isSpacingGiven: Bool) {
        self.lengths = lengths
        self.count = count
        self.estimate = estimate
        self.spacing = spacing
        self.isSpacingGiven = isSpacingGiven
    }

    func knownLength(of offset: Int, breadth: Double) -> Double? {
        guard lengths.indices.contains(offset), lengths[offset].isKnown(for: breadth) else { return nil }
        return lengths[offset].length
    }

    /// Where each one begins, with `breadth` across the line.
    func places(for breadth: CGFloat?) -> RowPlaces {
        if let places = known[breadth] { return places }
        let guess = estimate.length(breadth)
        var places = RowPlaces()
        if lengths.isEmpty { places.append(count, length: guess, gap: spacing) }
        for row in lengths {
            if row.isKnown(for: breadth) {
                places.append(1, length: row.length, gap: isSpacingGiven ? spacing : row.gap)
            } else {
                places.append(1, length: guess, gap: spacing)
            }
        }
        // A window that is resized asks for many.
        if known.count > 8 { known = [:] }
        known[breadth] = places
        return places
    }
}

/// The room of the rows of `span`, with nothing in it but a way to find them.
private func unmadeRows(_ span: LazyRowSpan, vertical: Bool) -> LayoutEngineBox {
    func places(_ proposal: ProposedLayoutSize) -> RowPlaces {
        span.unmade?.places(for: vertical ? proposal.width : proposal.height) ?? RowPlaces()
    }
    let node = LayoutEngineBox(measure: { proposal in
        let places = places(proposal)
        let length = places.end - places.lastGap
        return vertical ? LayoutSize(width: 0, height: length) : LayoutSize(width: length, height: 0)
    }, place: { frame, proposal in
        // Where they are follows the rows that are made.
        Graph.noteRead()
        let places = places(proposal)
        return [unmadeRowsItem(span, at: frame.origin) { offset in
            let start = places.start(of: offset), length = places.length(of: offset)
            return vertical
                ? LayoutRect(x: frame.origin.x, y: frame.origin.y + start, width: 0, height: length)
                : LayoutRect(x: frame.origin.x + start, y: frame.origin.y, width: length, height: 0)
        }]
    })
    node.lazyRows = span
    return node
}

extension LayoutEngineBox {
    /// Whether the region with the keyboard, `focused`, is in this node.
    fileprivate func hasKeyboard(_ focused: UInt64?, size: LayoutSize) -> Bool {
        guard let focused else { return false }
        return HiddenViews([(self, LayoutRect(size: size))]).contains(region: focused)
    }
}

/// Stands in the display list for the rows of `span`, which `scrollTo` finds where `frame` says each would be.
func unmadeRowsItem(
    _ span: LazyRowSpan, at origin: LayoutPoint, frame: @escaping (_ offset: Int) -> LayoutRect
) -> DisplayListItem {
    let region = HitRegion(id: 0, kind: .scrollTarget, virtualScrollTarget: { id in
        guard let position = span.rows.position(of: id, in: span.positions) else { return nil }
        return frame(position - span.positions.lowerBound)
    })
    return hitItem(region, frame: LayoutRect(origin: origin, size: .zero), identity: 0)
}
