import Foundation
import AtomicGraph

/// How a container places the parts of its content.
enum StackArrangement {
    /// Side by side, with a gap or the one each child wants, aligned across the row.
    /// With `mirrored`, the children go from the trailing side, as in a right-to-left layout.
    case row(spacing: () -> CGFloat?, alignment: () -> VerticalAlignment, mirrored: () -> Bool = { false })
    /// One above the other, with a gap, aligned across the column.
    case column(spacing: () -> CGFloat?, alignment: () -> HorizontalAlignment)
    /// The cells of a grid row, side by side until a grid places them in its columns.
    case gridRow(alignment: () -> VerticalAlignment?)
    /// The rows of a grid, with columns as wide as their widest cell.
    case grid(spacing: () -> CGFloat?, columnSpacing: () -> CGFloat?, alignment: () -> Alignment)
    /// One on top of another.
    case layers(alignment: () -> Alignment)
    /// Only the first one whose ideal size fits along the axes, or the last one.
    /// - Parameter around: How the container around places it, which is what a spacer or a divider inside goes by.
    indirect case fitting(axes: () -> Axis.Set, around: StackArrangement?)
    /// The cells of a lazy grid, kept apart until the grid places them.
    case cells
    /// As a `Layout` says.
    case custom(LayoutAdapter)
    /// As a closure does with them, such as a canvas with its symbols.
    case made(([LayoutEngineBox]) -> LayoutEngineBox)
}

extension StackArrangement {
    /// What the arrangement reads now, to tell a stack made the same way from one made otherwise; `nil` when it cannot be
    /// told, as with a `Layout` or a closure.
    var reading: Reading? {
        switch self {
        case let .row(spacing, alignment, mirrored): .row(spacing(), alignment(), mirrored())
        case let .column(spacing, alignment): .column(spacing(), alignment())
        case let .gridRow(alignment): .gridRow(alignment())
        case let .grid(spacing, columnSpacing, alignment): .grid(spacing(), columnSpacing(), alignment())
        case let .layers(alignment): .layers(alignment())
        case let .fitting(axes, around):
            if let around { around.reading.map { .fitting(axes().rawValue, $0) } } else { .fitting(axes().rawValue, nil) }
        case .cells: .cells
        case .custom, .made: nil
        }
    }

    indirect enum Reading: Equatable {
        case row(CGFloat?, VerticalAlignment, Bool)
        case column(CGFloat?, HorizontalAlignment)
        case gridRow(VerticalAlignment?)
        case grid(CGFloat?, CGFloat?, Alignment)
        case layers(Alignment)
        case fitting(Int8, Reading?)
        case cells
    }

    /// The axis along which the views are, if they are in a line.
    var axis: Axis? {
        switch self {
        case .row: .horizontal
        case .column: .vertical
        case .custom(let adapter): adapter.axis
        case .fitting(_, let around): around?.axis
        case .gridRow, .grid, .layers, .cells, .made: nil
        }
    }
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
///   - arrangement: Where each part goes, or `nil` for several views where one goes: they are stacked.
///   - inputs: Those of the content of the container, which may have more views beside these.
///   - areFixed: Whether the parts are always the same.
func arrangeOutputs(
    _ parts: @escaping () -> [ViewOutputs],
    as arrangement: StackArrangement?,
    inputs: ViewInputs,
    areFixed: Bool = false
) -> ViewOutputs {
    arrangeOutputs(parts, as: arrangement, in: inputs.owner, container: inputs.containerAround, modified: inputs.modifiedContainer,
                   areFixed: areFixed, hasViewReaders: inputs.requestedPreferences != nil)
}

func arrangeOutputs(
    _ parts: @escaping () -> [ViewOutputs],
    as arrangement: StackArrangement?,
    in owner: Subgraph,
    container: Int = 0,
    modified: Int = 0,
    areFixed: Bool = false,
    hasViewReaders: Bool = false
) -> ViewOutputs {
    let reused = LastValue<SameNodes, LayoutEngineBox>()
    var outputs = makeNodeOutputs(in: owner) {
        let engines = parts().map { childEngine($0[LayoutOutputKey.self]) }
        func make() -> LayoutEngineBox {
            StackNode.engine(children: engines, arrangement: arrangement, container: container, modified: modified)
        }
        // The same views, placed the same way, make the same stack: what is around it is not made again.
        guard let arrangement else { return reused.value(for: SameNodes(nodes: engines), make) }
        guard let reading = arrangement.reading else { return make() }
        return reused.value(for: SameNodes(nodes: engines, reading: reading), make)
    }
    if areFixed {
        combineAllPreferences(parts(), into: &outputs, in: owner)
    } else {
        setCombinedPreferences(into: &outputs, in: owner, hasViewReaders: hasViewReaders, parts: parts)
    }
    return outputs
}
