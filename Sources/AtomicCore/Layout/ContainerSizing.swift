import AtomicGraph
import Foundation

/// The size a container, such as a scroll view, shows of its content. Views sized relative to it follow it.
@_spi(Host) public final class ContainerExtent {
    private let size: Attribute<LayoutSize>
    private weak var host: GraphHost?
    private var last = LayoutSize.zero

    init(in owner: Subgraph, host: GraphHost?) {
        size = owner.apply { Attribute(value: LayoutSize.zero) }
        self.host = host
    }

    var value: LayoutSize { size.value }

    /// Hears the size as the container is laid out. The graph is being read then, so it is written right after.
    func update(_ new: LayoutSize) {
        guard last != new, let host else { return }
        last = new
        let weakSize = WeakAttribute(size)
        host.enqueueViewportUpdate { _ in weakSize.attribute?.value = new }
    }
}

/// Gives its content a size that follows the one of the container around it (`containerRelativeFrame`).
struct _ContainerRelativeFrameModifier: _RemoveGlobalActorIsolation, ViewModifier {
    let axes: Axis.Set
    let alignment: Alignment
    let length: (Double, Axis) -> Double

    func body(content: Content) -> some View {
        content
    }

    nonisolated static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        let extent = inputs.containerExtent
        weak let host = inputs.base.host
        wrapNode(&outputs, in: inputs) { child in
            let modifier = value.value
            let container = extent?.value ?? host?.viewportExtent ?? .zero
            let width: CGFloat? = modifier.axes.contains(.horizontal) && container.width > 0
                ? max(0, modifier.length(container.width, .horizontal)) : nil
            let height: CGFloat? = modifier.axes.contains(.vertical) && container.height > 0
                ? max(0, modifier.length(container.height, .vertical)) : nil
            func inside(_ proposal: ProposedLayoutSize) -> ProposedLayoutSize {
                ProposedLayoutSize(width: width ?? proposal.width, height: height ?? proposal.height)
            }
            let node = LayoutEngineBox(measure: { proposal in
                let size = child.size(inside(proposal))
                return LayoutSize(width: width ?? size.width, height: height ?? size.height)
            }, place: { frame, proposal in
                let size = child.size(inside(proposal))
                return child.items(in: LayoutRect(
                    x: frame.origin.x + (frame.width - size.width) * modifier.alignment.horizontal.factor,
                    y: frame.origin.y + (frame.height - size.height) * modifier.alignment.vertical.factor,
                    width: size.width, height: size.height))
            })
            node.blocksStandardGuides = true
            return node
        }
        return outputs
    }
}

nonisolated extension View {
    /// Makes this view as large as the container around it along `axes`: the scroll view, or the window
    /// (`SwiftUI.View.containerRelativeFrame(_:alignment:)`).
    nonisolated public func containerRelativeFrame(_ axes: Axis.Set, alignment: Alignment = .center) -> some View {
        modifier(_ContainerRelativeFrameModifier(axes: axes, alignment: alignment) { length, _ in length })
    }

    /// Sizes this view with what `length` makes of the size of the container around it
    /// (`SwiftUI.View.containerRelativeFrame(_:alignment:_:)`).
    nonisolated public func containerRelativeFrame(
        _ axes: Axis.Set, alignment: Alignment = .center, _ length: @escaping (CGFloat, Axis) -> CGFloat
    ) -> some View {
        modifier(_ContainerRelativeFrameModifier(axes: axes, alignment: alignment) {
            Double(length(CGFloat($0), $1))
        })
    }

    /// Sizes this view so that `count` of them, `spacing` apart, fill the container around it, taking the room of
    /// `span` (`SwiftUI.View.containerRelativeFrame(_:count:span:spacing:alignment:)`).
    nonisolated public func containerRelativeFrame(
        _ axes: Axis.Set, count: Int, span: Int = 1, spacing: CGFloat, alignment: Alignment = .center
    ) -> some View {
        modifier(_ContainerRelativeFrameModifier(axes: axes, alignment: alignment) { length, _ in
            let gap = Double(spacing)
            let one = (length - gap * Double(count - 1)) / Double(max(1, count))
            return one * Double(span) + gap * Double(span - 1)
        })
    }
}

// MARK: - The shape of the container

/// The shape set with `containerShape`, and where it was drawn.
final class ContainerShape: @unchecked Sendable {
    private let path: (LayoutRect, Double) -> Path
    /// The frame of the container, in the coordinates of the drawing.
    fileprivate(set) var frame: LayoutRect?

    fileprivate init<S: InsettableShape>(_ shape: S) {
        path = { shape.inset(by: CGFloat($1)).path(in: $0) }
    }

    /// The shape for a view in `rect` inside the container, that far in from its edges.
    func path(in rect: LayoutRect) -> Path {
        guard let frame else { return path(rect, 0) }
        let inset = min(rect.minX - frame.minX, rect.minY - frame.minY, frame.maxX - rect.maxX, frame.maxY - rect.maxY)
        guard inset > 0 else { return path(rect, 0) }
        return path(LayoutRect(x: rect.minX - inset, y: rect.minY - inset, width: rect.width + 2 * inset,
                               height: rect.height + 2 * inset), inset)
    }

    /// The shape of the container the view being drawn is in.
    @TaskLocal static var current: ContainerShape?
}

struct _ContainerShapeDrawingModifier<S: InsettableShape>: _RemoveGlobalActorIsolation, ViewModifier {
    let shape: S

    func body(content: Content) -> some View {
        content
    }

    nonisolated static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, in: inputs) { child in
            let container = ContainerShape(value.value.shape)
            return child.redrawing { frame in
                container.frame = frame
                return ContainerShape.$current.withValue(container) { child.items(in: frame) }
            }
        }
        return outputs
    }
}

nonisolated extension View {
    /// Gives `ContainerRelativeShape` its shape in this view: `shape`, with corners that follow how far in it is drawn
    /// (`SwiftUI.View.containerShape(_:)`).
    nonisolated public func containerShape<T: InsettableShape>(_ shape: T) -> some View {
        modifier(_ContainerShapeDrawingModifier(shape: shape))
    }
}

/// Draws a view inside of `around`, which sets what its shapes look at.
struct _DrawingAround: _RemoveGlobalActorIsolation, ViewModifier {
    let around: ((() -> Void) -> Void)

    func body(content: Content) -> some View { content }

    nonisolated static func _makeView(
        modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, in: inputs) { child in
            let around = value.value.around
            return child.redrawing { frame in
                var items: [DisplayListItem] = []
                Graph.noteRead()
                around { items = child.items(in: frame) }
                return items
            }
        }
        return outputs
    }
}

nonisolated extension View {
    @_spi(Host) nonisolated public func _drawing(_ around: @escaping (() -> Void) -> Void) -> some View {
        modifier(_DrawingAround(around: around))
    }
}
