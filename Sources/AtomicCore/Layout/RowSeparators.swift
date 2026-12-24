import AtomicGraph

private enum RowSeparatorLeading: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat { context[.leading] }
}

private enum RowSeparatorTrailing: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat { context[.trailing] }
}

extension HorizontalAlignment {
    /// Where the line under a row of a list starts (`SwiftUI.HorizontalAlignment.listRowSeparatorLeading`).
    public static let listRowSeparatorLeading = HorizontalAlignment(RowSeparatorLeading.self)
    /// Where it ends (`SwiftUI.HorizontalAlignment.listRowSeparatorTrailing`).
    public static let listRowSeparatorTrailing = HorizontalAlignment(RowSeparatorTrailing.self)
}

/// Draws a line over the bottom of a row, or its top, from `leading` to `trailing` points inside of its sides unless the
/// row has guides that say where it starts or ends.
public struct _RowLineModifier<Line: View>: _RemoveGlobalActorIsolation, ViewModifier {
    let line: Line
    let isTop: Bool
    let leading: Double
    let trailing: Double

    public func body(content: Content) -> some View { content }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_RowLineModifier<Line>>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let lineOutputs = Line._makeView(view: modifier[\.line], inputs: inputs.arranged(nil))
        let line = lineOutputs[LayoutOutputKey.self]
        let container = modifier.value
        wrapNode(&outputs, owner: inputs.owner) { row in
            let over = childEngine(line)
            let sides = container.value
            return row.redrawing { frame in
                let dimensions = row.dimensions(frame.size)
                let start = dimensions.explicitValue(HorizontalAlignment.listRowSeparatorLeading.guide) ?? sides.leading
                let end = dimensions.explicitValue(HorizontalAlignment.listRowSeparatorTrailing.guide)
                    ?? frame.width - sides.trailing
                let width = max(0, end - start)
                let height = Double(over.size(ProposedLayoutSize(width: width, height: nil)).height)
                return row.items(in: frame) + over.items(in: LayoutRect(
                    x: frame.origin.x + start, y: sides.isTop ? frame.origin.y : frame.maxY - height,
                    width: width, height: height))
            }
        }
        return outputs
    }
}

nonisolated extension View {
    /// Draws the line of a list at an edge of this row.
    nonisolated public func _rowLine<Line: View>(
        isTop: Bool = false, leading: Double, trailing: Double, @ViewBuilder _ line: () -> Line
    ) -> some View {
        modifier(_RowLineModifier(line: line(), isTop: isTop, leading: leading, trailing: trailing))
    }
}

/// Gives a row of a list the whole width and a height in whole points, as the tables of the Mac do. What is lower stays
/// in the middle.
public struct _RowHeightModifier: _RemoveGlobalActorIsolation, ViewModifier {
    let minimum: Double

    public func body(content: Content) -> some View { content }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_RowHeightModifier>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let minimum = modifier[\.minimum].value
        wrapNode(&outputs, owner: inputs.owner) { child in
            let minimum = minimum.value
            func content(in size: LayoutSize) -> LayoutRect {
                let own = child.size(ProposedLayoutSize(width: size.width, height: nil))
                return LayoutRect(x: 0, y: (size.height - own.height) / 2, width: own.width, height: own.height)
            }
            let node = LayoutEngineBox(
                priority: child.priority,
                measure: { proposal in
                    let own = child.size(ProposedLayoutSize(width: proposal.width, height: nil))
                    // What is a hair over a whole height does not take a point more.
                    return LayoutSize(width: proposal.width ?? own.width,
                                      height: max(minimum, (Double(own.height) - 0.001).rounded(.up)))
                },
                draw: { frame in
                    let place = content(in: frame.size)
                    return child.items(in: LayoutRect(x: frame.minX + place.minX, y: frame.minY + place.minY,
                                                      width: place.width, height: place.height))
                })
            node.forwardGuides(of: child, region: content)
            return node
        }
        return outputs
    }
}

nonisolated extension View {
    /// Takes the whole width, and a height in whole points of at least `minimum`.
    nonisolated public func _rowHeight(minimum: Double) -> some View { modifier(_RowHeightModifier(minimum: minimum)) }
}
