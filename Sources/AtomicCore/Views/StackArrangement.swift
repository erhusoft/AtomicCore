import AtomicGraph

/// How a container places the parts of its content one after another.
enum StackArrangement {
    /// Side by side, with a gap.
    case row(spacing: () -> Double)
    /// One above the other, with a gap.
    case column(spacing: () -> Double)
}

/// A tuple whose elements can be built as separate parts for a container to arrange.
protocol PartProducingTuple {
    func partOutputs(source: @escaping () -> Any, inputs: ViewInputs) -> [ViewOutputs]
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
            let size = { part[LayoutOutputKey.self]?.value.engine.size(ProposedLayoutSize.unspecified) }
            switch arrangement {
            case nil:
                merged.append(contentsOf: items)
            case .row(let spacing):
                let width = items.reduce(size()?.width ?? 0) { max($0, $1.frame.x + max($1.size.width, 0)) }
                for var item in items {
                    item.frame.x += offset
                    merged.append(item)
                }
                offset += width + spacing()
            case .column(let spacing):
                let height = items.reduce(size()?.height ?? 0) { max($0, $1.frame.y + max($1.size.height, 0)) }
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
        let engines = parts().compactMap { $0[LayoutOutputKey.self]?.value.engine }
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

/// Builds `content` as separate parts (the elements of a tuple, the rows of a `ForEach` or a single view) and
/// arranges them.
func makeArrangedOutputs<Content: View>(
    of content: Attribute<Content>,
    as arrangement: StackArrangement,
    inputs: ViewInputs
) -> ViewOutputs {
    if let tuple = content.value as? PartProducingTuple {
        let parts = tuple.partOutputs(source: { content.value }, inputs: inputs)
        return arrangeOutputs({ parts }, as: arrangement, in: inputs.owner)
    }
    if let rows = content.value as? any RowProducingView {
        return rows.makeRows(reading: { content.value }, arrangement: arrangement, inputs: inputs)
    }
    let part = Content._makeView(view: _GraphValue(value: content), inputs: inputs)
    return arrangeOutputs({ [part] }, as: arrangement, in: inputs.owner)
}
