import AtomicGraph

enum GridCellAnchorKey: LayoutValueKey {
    static var defaultValue: UnitPoint? { nil }
}

enum GridCellUnsizedAxesKey: LayoutValueKey {
    static var defaultValue: Axis.Set { [] }
}

enum GridColumnAlignmentKey: LayoutValueKey {
    static var defaultValue: HorizontalAlignment? { nil }
}

nonisolated extension View {
    /// Places this view in its grid cell at `anchor`, whatever the grid's alignment
    /// (`SwiftUI.View.gridCellAnchor(_:)`).
    nonisolated public func gridCellAnchor(_ anchor: UnitPoint) -> some View {
        modifier(_LayoutValueModifier<GridCellAnchorKey>(value: anchor))
    }

    /// Keeps this view from making its column wider or its row taller along `axes`
    /// (`SwiftUI.View.gridCellUnsizedAxes(_:)`).
    nonisolated public func gridCellUnsizedAxes(_ axes: Axis.Set) -> some View {
        modifier(_LayoutValueModifier<GridCellUnsizedAxesKey>(value: axes))
    }

    /// Aligns the cells of this view's grid column with `guide` (`SwiftUI.View.gridColumnAlignment(_:)`).
    nonisolated public func gridColumnAlignment(_ guide: HorizontalAlignment) -> some View {
        modifier(_LayoutValueModifier<GridColumnAlignmentKey>(value: guide))
    }
}
