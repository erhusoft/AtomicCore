import AtomicGraph

/// How a container places the parts of its content.
enum StackArrangement {
    /// Side by side, with a gap or the one each child wants, aligned across the row.
    /// With `mirrored`, the children go from the trailing side, as in a right-to-left layout.
    case row(spacing: () -> Double?, alignment: () -> VerticalAlignment, mirrored: () -> Bool = { false })
    /// One above the other, with a gap, aligned across the column.
    case column(spacing: () -> Double?, alignment: () -> HorizontalAlignment)
    /// The cells of a grid row, side by side until a grid places them in its columns.
    case gridRow(spacing: () -> Double, alignment: () -> VerticalAlignment?)
    /// The rows of a grid, with columns as wide as their widest cell.
    case grid(spacing: () -> Double?, columnSpacing: () -> Double, alignment: () -> Alignment)
    /// One on top of another.
    case layers(alignment: () -> Alignment)
    /// Only the first one whose ideal size fits along the axes, or the last one.
    case fitting(axes: () -> Axis.Set)
    /// The cells of a lazy grid, kept apart until the grid places them.
    case cells
    /// As a `Layout` says.
    case custom(LayoutAdapter)
    /// As a closure does with them, such as a canvas with its symbols.
    case made(([LayoutEngineBox]) -> LayoutEngineBox)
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
    var outputs = makeNodeOutputs(in: owner) {
        let engines = parts().map { childEngine($0[LayoutOutputKey.self]) }
        return StackNode.engine(children: engines, arrangement: arrangement)
    }
    outputs[PreferenceOutputKey.self] = makeCombinedPreferences(in: owner) {
        parts().map { $0[PreferenceOutputKey.self] }
    }
    return outputs
}
