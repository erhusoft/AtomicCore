import AtomicGraph

/// A view of the platform that takes part in the layout. The host shows it where its item is drawn.
///
/// It is made once for each place in the view tree, and let go with it.
open class PlatformViewHandle: Equatable, @unchecked Sendable {
    public init() {}

    /// Brings the platform's view up to date with `value`, the view that describes it.
    open func update(_ value: Any, environment: EnvironmentValues) {}

    /// The size the platform's view takes when it is offered `proposal`.
    open func size(for proposal: ProposedLayoutSize) -> LayoutSize { .zero }

    /// How far from its top the first and the last baseline of the platform's view are when it takes `size`. A view
    /// without text has them at its edges.
    open func baselines(in size: LayoutSize) -> (first: Double, last: Double) { (0, size.height) }

    public static func == (lhs: PlatformViewHandle, rhs: PlatformViewHandle) -> Bool { lhs === rhs }
}

/// Puts a view of the platform in the view tree.
@_spi(Host) public struct _PlatformViewPrimitive: _RemoveGlobalActorIsolation, View {
    public typealias Body = Never

    let value: Any
    let make: (EnvironmentValues) -> PlatformViewHandle

    /// - Parameters:
    ///   - value: What describes the platform's view, given to the handle each time it changes.
    ///   - make: Makes the handle, the first time the view is laid out.
    @_spi(Host) public init(_ value: Any, make: @escaping (EnvironmentValues) -> PlatformViewHandle) {
        self.value = value
        self.make = make
    }

    public var body: Never {
        fatalError("_PlatformViewPrimitive is a primitive view")
    }

    private final class Place: Remembering {
        var handle: PlatformViewHandle?

        /// The platform's view may have anything.
        var remembersSomething: Bool { handle != nil }
        var needsItsRow: Bool { remembersSomething }
    }

    nonisolated public static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs {
        let source = view.value
        let environment = inputs.base.environment
        let place = Place()
        inputs.rowScope?.memory.add(place)
        return makeNodeOutputs(in: inputs.owner) {
            let primitive = source.value
            let values = environment.value
            let handle = place.handle ?? primitive.make(values)
            place.handle = handle
            handle.update(primitive.value, environment: values)
            let identity = displayIdentity(source.id)
            let node = LayoutEngineBox(measure: { handle.size(for: $0) }, draw: { frame in
                [DisplayListItem(frame: frame.origin, size: frame.size, version: DisplayVersion(value: 1),
                                 identity: identity, payload: 6, content: .platformView(handle))]
            })
            node.alignmentGuides = [
                VerticalAlignment.firstTextBaseline.guide: {
                    CGFloat(handle.baselines(in: LayoutSize(width: $0.width, height: $0.height)).first)
                },
                VerticalAlignment.lastTextBaseline.guide: {
                    CGFloat(handle.baselines(in: LayoutSize(width: $0.width, height: $0.height)).last)
                },
            ]
            return node
        }
    }

    nonisolated public static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}

/// Where the host shows a view of the platform, in the coordinates of the drawing.
@_spi(Host) public struct PlatformViewPlacement {
    public var handle: PlatformViewHandle
    /// The size it was laid out with. It is drawn as large as `frame`, which is not the same inside a scale.
    public var size: LayoutSize
    public var frame: LayoutRect
    /// What the clips around it let through, or `nil` without any.
    public var clip: LayoutRect?
    public var cornerRadius: Double
    public var opacity: Double
    /// The place of its item in the list.
    public var index: Int
}

private extension ProjectionTransform {
    /// The rectangle that holds `rect` once transformed.
    func bounds(of rect: LayoutRect) -> LayoutRect {
        let left = rect.origin.x, right = left + rect.width, top = rect.origin.y, bottom = top + rect.height
        let corners = [(left, top), (right, top), (left, bottom), (right, bottom)].map { projected(LayoutPoint(x: $0.0, y: $0.1)) }
        let xs = corners.map(\.x), ys = corners.map(\.y)
        return LayoutRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
    }
}

extension DisplayList {
    /// The views of the platform in the list, back to front.
    @_spi(Host) public func platformViews() -> [PlatformViewPlacement] {
        guard items.contains(where: { $0.contentKind == .platformView }) else { return [] }
        var found: [PlatformViewPlacement] = []
        walk(items) { index, item, space in
            guard item.contentKind == .platformView, case .platformView(let handle)? = item.content else { return }
            var clip: LayoutRect?
            var radius = 0.0
            for next in space.clips {
                let rect = next.fromDrawing.inverted().bounds(of: next.rect)
                guard let current = clip else {
                    (clip, radius) = (rect, next.cornerRadius)
                    continue
                }
                let left = max(current.origin.x, rect.origin.x), top = max(current.origin.y, rect.origin.y)
                let both = LayoutRect(
                    x: left, y: top,
                    width: max(0, min(current.origin.x + current.width, rect.origin.x + rect.width) - left),
                    height: max(0, min(current.origin.y + current.height, rect.origin.y + rect.height) - top))
                // The corners are those of the clip that is left whole.
                radius = both == rect ? next.cornerRadius : both == current ? radius : 0
                clip = both
            }
            found.append(PlatformViewPlacement(
                handle: handle, size: item.size,
                frame: space.fromDrawing.inverted().bounds(of: LayoutRect(origin: item.frame, size: item.size)),
                clip: clip, cornerRadius: radius, opacity: space.isHidden ? 0 : space.opacity, index: index))
        }
        return found
    }

    /// The items before the first of the items at `cuts`, those between each one and the next, and those after the last,
    /// each part with the effects that are open where it starts. Parts with nothing to draw are empty.
    @_spi(Host) public func parts(cutAt cuts: [Int]) -> [DisplayList] {
        var parts: [DisplayList] = []
        var open: [DisplayListItem] = []
        var part: [DisplayListItem] = []
        var draws = false
        func close() {
            let end = DisplayListItem(frame: .zero, size: .zero, version: DisplayVersion(value: 1), identity: 0, payload: 4,
                                      content: .endEffect)
            parts.append(DisplayList(items: draws ? part + open.map { _ in end } : []))
            part = open
            draws = false
        }
        var next = cuts.makeIterator()
        var cut = next.next()
        for (index, item) in items.enumerated() {
            if index == cut {
                close()
                cut = next.next()
                continue
            }
            part.append(item)
            guard let content = item.content else { continue }
            if case .endEffect = content {
                _ = open.popLast()
            } else if content.opensEffect {
                open.append(item)
            } else if item.isDrawing {
                if case .hitRegion = content { continue }
                draws = true
            }
        }
        close()
        return parts
    }
}
