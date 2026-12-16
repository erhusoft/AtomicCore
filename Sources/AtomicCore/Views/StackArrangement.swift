import AtomicGraph

/// How a container places the parts of its content one after another.
enum StackArrangement {
    /// Side by side, with a gap.
    case row(spacing: () -> Double)
    /// One above the other, with a gap.
    case column(spacing: () -> Double)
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
        var merged: [DisplayListItem] = []
        var offset = 0.0
        for part in parts() {
            let items = part[DisplayListOutputKey.self]?.value.items ?? []
            guard let arrangement else {
                merged.append(contentsOf: items)
                continue
            }
            if isAbsent(part) { continue }
            // The part moves as one block, as large as what it measures or draws.
            let size = part[LayoutOutputKey.self]?.value.engine.size(ProposedLayoutSize.unspecified)
            switch arrangement {
            case .row(let spacing):
                let width = items.reduce(size?.width ?? 0) { max($0, $1.frame.x + max($1.size.width, 0)) }
                for var item in items {
                    item.frame.x += offset
                    merged.append(item)
                }
                offset += width + spacing()
            case .column(let spacing):
                var height = items.reduce(size?.height ?? 0) { max($0, $1.frame.y + max($1.size.height, 0)) }
                // Drawings without a height of their own, such as a color, still take a line.
                if height <= 0 { height = 22 }
                for var item in items {
                    item.frame.y += offset
                    merged.append(item)
                }
                offset += height + spacing()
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
        case .row(let spacing): return StackLayout.horizontal(children: engines, spacing: spacing())
        case .column(let spacing): return StackLayout.vertical(children: engines, spacing: spacing())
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
