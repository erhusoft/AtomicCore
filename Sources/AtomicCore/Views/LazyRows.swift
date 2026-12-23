import AtomicGraph

/// The rows of a `ForEach` in a lazy stack or grid inside a scroll view. Only those near what the scroll view shows are
/// made; the others take the room that the ones already made take on average.
///
/// Once made, a row is kept while its element is there, with its state, though it is only drawn when it is near.
final class LazyRows {
    /// Changes when the elements do, so that the position of a row means something else.
    fileprivate(set) var generation = 0
    fileprivate var makeRows: (Range<Int>) -> Void = { _ in }
    fileprivate var findRow: (AnyHashable) -> Int? = { _ in nil }

    /// Makes the rows at `positions`.
    func make(_ positions: Range<Int>) { makeRows(positions) }

    /// The position of the row that `scrollTo` knows as `id`.
    func position(of id: AnyHashable) -> Int? { findRow(id) }
}

/// The part of some `LazyRows` that a node stands for: a row that is made, or several in a row that are not.
struct LazyRowSpan {
    let rows: LazyRows
    let positions: Range<Int>
    let isMade: Bool

    subscript(offset: Int) -> LazyRowSpan {
        let position = positions.lowerBound + offset
        return LazyRowSpan(rows: rows, positions: position..<(position + 1), isMade: isMade)
    }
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
private final class MadeRows<ID: Hashable> {
    var ids: Set<ID> = []
    /// Where each of the rows of the container goes among all of them.
    var positions: [Int] = []
    var container: DynamicContainer<ID>?
    var revision: UInt64 = 0
}

/// Makes the rows that were asked for and releases those whose elements are gone.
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
        made.positions = positions
        made.container?.update(ids: kept)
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
    makeContainer: () -> DynamicContainer<ID>
) -> ViewOutputs {
    let owner = inputs.owner
    let made = MadeRows<ID>()
    made.container = makeContainer()
    let revision = owner.apply { Attribute(value: 0 as UInt64) }
    let current = owner.apply { Attribute(LazyRowsRule(ids: ids, revision: revision, made: made)) }
    let weakRevision = WeakAttribute(revision)
    let lazyRows = LazyRows()
    var lastIDs: [ID] = []
    let vertical = if case .row = arrangement { false } else { true }

    var outputs = makeNodeOutputs(in: owner) {
        _ = current.value
        let ids = ids()
        if ids != lastIDs {
            lastIDs = ids
            lazyRows.generation += 1
        }
        lazyRows.makeRows = { positions in
            let wanted = ids[positions.clamped(to: ids.indices)]
            guard !made.ids.isSuperset(of: wanted), let revision = weakRevision.attribute else { return }
            made.ids.formUnion(wanted)
            revision.value += 1
        }
        lazyRows.findRow = { id in
            if let explicitID, let position = ids.firstIndex(where: { explicitID($0) == id }) { return position }
            return (id.base as? ID).flatMap { ids.firstIndex(of: $0) }
        }

        let rows = (made.container?.items ?? []).map { childEngine($0.outputs[LayoutOutputKey.self]) }
        let estimate = RowEstimate(rows, vertical: vertical)
        let own = rows.first?.spacing ?? NodeSpacing()
        let spacing: Double = switch arrangement {
        case .row(let spacing, _, _): spacing() ?? own.distance(to: own, horizontal: true)
        case .column(let spacing, _): spacing() ?? own.distance(to: own, horizontal: false)
        default: 0
        }
        var children: [LayoutEngineBox] = []
        var next = 0
        func leaveOut(until end: Int) {
            guard end > next else { return }
            children.append(unmadeRows(LazyRowSpan(rows: lazyRows, positions: next..<end, isMade: false),
                                       estimate: estimate, spacing: spacing, vertical: vertical))
            children.last?.spacingSource = rows.first.map { .node($0, keeping: .all) } ?? .standard
        }
        for (position, row) in zip(made.positions, rows) {
            leaveOut(until: position)
            row.lazyRows = LazyRowSpan(rows: lazyRows, positions: position..<(position + 1), isMade: true)
            children.append(row)
            next = position + 1
        }
        leaveOut(until: ids.count)
        return StackNode.engine(children: children, arrangement: arrangement)
    }
    outputs[PreferenceOutputKey.self] = makeCombinedPreferences(in: owner) {
        _ = current.value
        return (made.container?.items ?? []).map { $0.outputs[PreferenceOutputKey.self] }
    }
    return outputs
}

/// How long a row that is not made may be: the average of those that are.
private final class RowEstimate {
    private let rows: [LayoutEngineBox]
    private let vertical: Bool
    private var known: [CGFloat?: Double] = [:]

    init(_ rows: [LayoutEngineBox], vertical: Bool) {
        self.rows = rows
        self.vertical = vertical
    }

    /// The length for `breadth` across the line.
    func length(_ breadth: CGFloat?) -> Double {
        if let length = known[breadth] { return length }
        let proposal = vertical ? ProposedLayoutSize(width: breadth, height: nil)
            : ProposedLayoutSize(width: nil, height: breadth)
        let total = rows.reduce(0.0) { $0 + (vertical ? $1.size(proposal).height : $1.size(proposal).width) }
        let length = rows.isEmpty ? 0 : total / Double(rows.count)
        known[breadth] = length
        return length
    }
}

/// The room of the rows of `span`, with nothing in it but a way to find them.
private func unmadeRows(_ span: LazyRowSpan, estimate: RowEstimate, spacing: Double, vertical: Bool) -> LayoutEngineBox {
    let count = Double(span.positions.count)
    let node = LayoutEngineBox(measure: { proposal in
        let length = estimate.length(vertical ? proposal.width : proposal.height) * count + spacing * (count - 1)
        return vertical ? LayoutSize(width: 0, height: length) : LayoutSize(width: length, height: 0)
    }, draw: { frame in
        let step = ((vertical ? frame.height : frame.width) + spacing) / count
        return [unmadeRowsItem(span, at: frame.origin) { offset in
            let start = Double(offset) * step
            return vertical
                ? LayoutRect(x: frame.origin.x, y: frame.origin.y + start, width: 0, height: step - spacing)
                : LayoutRect(x: frame.origin.x + start, y: frame.origin.y, width: step - spacing, height: 0)
        }]
    })
    node.lazyRows = span
    return node
}

/// Stands in the display list for the rows of `span`, which `scrollTo` finds where `frame` says each would be.
func unmadeRowsItem(
    _ span: LazyRowSpan, at origin: LayoutPoint, frame: @escaping (_ offset: Int) -> LayoutRect
) -> DisplayListItem {
    let region = HitRegion(id: 0, kind: .scrollTarget, virtualScrollTarget: { id in
        guard let position = span.rows.position(of: id), span.positions.contains(position) else { return nil }
        return frame(position - span.positions.lowerBound)
    })
    return hitItem(region, frame: LayoutRect(origin: origin, size: .zero), identity: 0)
}
