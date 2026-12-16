import AtomicGraph

/// How a container places the parts of its content.
enum StackArrangement {
    /// Side by side, with a gap, aligned across the row.
    case row(spacing: () -> Double, alignment: () -> VerticalAlignment)
    /// One above the other, with a gap, aligned across the column.
    case column(spacing: () -> Double, alignment: () -> HorizontalAlignment)
    /// One on top of another.
    case layers(alignment: () -> Alignment)
}

extension HorizontalAlignment {
    /// The share of the spare width that goes before the aligned view.
    var factor: Double {
        switch self {
        case .center: 0.5
        case .trailing: 1
        default: 0
        }
    }
}

extension VerticalAlignment {
    /// The share of the spare height that goes above the aligned view. Text baselines are not resolved.
    var factor: Double {
        switch self {
        case .center: 0.5
        case .bottom: 1
        default: 0
        }
    }
}

/// Combines the outputs of several parts.
/// - Parameters:
///   - parts: Reads the current parts, registering the dependency that changes them.
///   - arrangement: Where each part goes, or `nil` to leave every item where its part put it and only add up the
///     sizes, as a tuple of views does.
///   - owner: The subgraph of the container.
func arrangeOutputs(
    _ parts: @escaping () -> [ViewOutputs],
    as arrangement: StackArrangement?,
    in owner: Subgraph
) -> ViewOutputs {
    var outputs = ViewOutputs()
    outputs[DisplayListOutputKey.self] = makeDisplayListOutput(in: owner) {
        guard let arrangement else {
            return parts().flatMap { $0[DisplayListOutputKey.self]?.value.items ?? [] }
        }

        // Each part moves as one block, as large as what it measures or draws.
        let blocks = parts().filter { !isAbsent($0) }.map { part in
            let items = part[DisplayListOutputKey.self]?.value.items ?? []
            let size = part[LayoutOutputKey.self]?.value.engine.size(ProposedLayoutSize.unspecified)
            return (
                items: items,
                width: items.reduce(size?.width ?? 0) { max($0, $1.frame.x + max($1.size.width, 0)) },
                height: items.reduce(size?.height ?? 0) { max($0, $1.frame.y + max($1.size.height, 0)) }
            )
        }
        let width = blocks.reduce(0) { max($0, $1.width) }
        let height = blocks.reduce(0) { max($0, $1.height) }
        // A block without a size of its own, such as a color, is not moved by the alignment.
        func inset(_ extent: Double, in available: Double, _ factor: Double) -> Double {
            extent > 0 ? (available - extent) * factor : 0
        }

        var merged: [DisplayListItem] = []
        var offset = 0.0
        for block in blocks {
            var origin = LayoutPoint(x: 0, y: 0)
            switch arrangement {
            case .row(let spacing, let alignment):
                origin = LayoutPoint(x: offset, y: inset(block.height, in: height, alignment().factor))
                offset += block.width + spacing()
            case .column(let spacing, let alignment):
                origin = LayoutPoint(x: inset(block.width, in: width, alignment().factor), y: offset)
                // Drawings without a height of their own still take a line.
                offset += (block.height > 0 || block.items.isEmpty ? block.height : 22) + spacing()
            case .layers(let alignment):
                origin = LayoutPoint(x: inset(block.width, in: width, alignment().horizontal.factor),
                                     y: inset(block.height, in: height, alignment().vertical.factor))
            }
            for var item in block.items {
                item.frame.x += origin.x
                item.frame.y += origin.y
                merged.append(item)
            }
        }
        return merged
    }
    outputs[LayoutOutputKey.self] = makeLayoutOutput(in: owner) {
        let parts = parts()
        let present = arrangement == nil ? parts : parts.filter { !isAbsent($0) }
        let engines = present.compactMap { $0[LayoutOutputKey.self]?.value.engine }
        switch arrangement {
        case nil: return StackLayout.vertical(children: engines, spacing: 0)
        case .row(let spacing, _): return StackLayout.horizontal(children: engines, spacing: spacing())
        case .column(let spacing, _): return StackLayout.vertical(children: engines, spacing: spacing())
        case .layers:
            return LayoutEngineBox { proposal in
                engines.reduce(into: LayoutSize(width: 0, height: 0)) { largest, engine in
                    let size = engine.size(proposal)
                    largest.width = max(largest.width, size.width)
                    largest.height = max(largest.height, size.height)
                }
            }
        }
    }
    outputs[PreferenceOutputKey.self] = makeCombinedPreferences(in: owner) {
        parts().map { $0[PreferenceOutputKey.self] }
    }
    return outputs
}

/// Whether a part neither draws nor takes room, like an optional view that is not there. It gets no spacing.
private func isAbsent(_ part: ViewOutputs) -> Bool {
    guard part[DisplayListOutputKey.self]?.value.items.isEmpty ?? true else { return false }
    let size = part[LayoutOutputKey.self]?.value.engine.size(ProposedLayoutSize.unspecified)
    return (size?.width ?? 0) == 0 && (size?.height ?? 0) == 0
}
