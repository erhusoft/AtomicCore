import Foundation
import AtomicGraph

/// A container view that arranges its child views in a grid that grows vertically, creating items only as needed (`SwiftUI.LazyVGrid`).
public struct LazyVGrid<Content: View>: _RemoveGlobalActorIsolation, View {
    public typealias Body = Never

    public let columns: [GridItem]
    public let alignment: HorizontalAlignment
    public let spacing: CGFloat?
    public let pinnedViews: PinnedScrollableViews
    public let content: Content

    public init(
        columns: [GridItem],
        alignment: HorizontalAlignment = .center,
        spacing: CGFloat? = nil,
        pinnedViews: PinnedScrollableViews = .init(),
        @ViewBuilder content: () -> Content
    ) {
        self.columns = columns
        self.alignment = alignment
        self.spacing = spacing
        self.pinnedViews = pinnedViews
        self.content = content()
    }

    public var body: Never {
        fatalError("LazyVGrid.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<LazyVGrid<Content>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let window = LazyViewportWindow()
        var outputs = Content._makeView(
            view: _GraphValue(value: inputs.owner.apply { Attribute(LazyVGridContentRule(grid: view.value)) }),
            inputs: inputs.arrangedLazily(.cells, window: window)
        )
        let grid = view.value
        let cache = LazyGridSizeCache(in: inputs.owner, host: inputs.base.host)
        wrapNode(&outputs, owner: inputs.owner, isContainer: true) { child in
            cache.readRevision()
            return LazyGridLayout.engine(
                cells: child.lazyCells ?? [child], items: grid.value.columns, vertical: true,
                spacing: grid.value.spacing, pinned: grid.value.pinnedViews,
                alignment: Alignment(horizontal: grid.value.alignment, vertical: .center),
                cache: cache, window: window)
        }
        return outputs
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<LazyVGrid<Content>>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}

private struct LazyVGridContentRule<Content: View>: Rule {
    let grid: Attribute<LazyVGrid<Content>>

    var value: Content {
        grid.value.content
    }
}

/// A container view that arranges its child views in a grid that grows horizontally, creating items only as needed (`SwiftUI.LazyHGrid`).
public struct LazyHGrid<Content: View>: _RemoveGlobalActorIsolation, View {
    public typealias Body = Never

    public let rows: [GridItem]
    public let alignment: VerticalAlignment
    public let spacing: CGFloat?
    public let pinnedViews: PinnedScrollableViews
    public let content: Content

    public init(
        rows: [GridItem],
        alignment: VerticalAlignment = .center,
        spacing: CGFloat? = nil,
        pinnedViews: PinnedScrollableViews = .init(),
        @ViewBuilder content: () -> Content
    ) {
        self.rows = rows
        self.alignment = alignment
        self.spacing = spacing
        self.pinnedViews = pinnedViews
        self.content = content()
    }

    public var body: Never {
        fatalError("LazyHGrid.body cannot be evaluated directly")
    }

    nonisolated public static func _makeView(
        view: _GraphValue<LazyHGrid<Content>>,
        inputs: _ViewInputs
    ) -> _ViewOutputs {
        let window = LazyViewportWindow()
        var outputs = Content._makeView(
            view: _GraphValue(value: inputs.owner.apply { Attribute(LazyHGridContentRule(grid: view.value)) }),
            inputs: inputs.arrangedLazily(.cells, window: window)
        )
        let grid = view.value
        let cache = LazyGridSizeCache(in: inputs.owner, host: inputs.base.host)
        wrapNode(&outputs, owner: inputs.owner, isContainer: true) { child in
            cache.readRevision()
            return LazyGridLayout.engine(
                cells: child.lazyCells ?? [child], items: grid.value.rows, vertical: false,
                spacing: grid.value.spacing, pinned: grid.value.pinnedViews,
                alignment: Alignment(horizontal: .center, vertical: grid.value.alignment),
                cache: cache, window: window)
        }
        return outputs
    }

    nonisolated public static func _makeViewList(
        view: _GraphValue<LazyHGrid<Content>>,
        inputs: _ViewListInputs
    ) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}

private struct LazyHGridContentRule<Content: View>: Rule {
    let grid: Attribute<LazyHGrid<Content>>

    var value: Content {
        grid.value.content
    }
}
