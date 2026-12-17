import AtomicGraph

/// Shows the part of its content that fits, moved by what has been scrolled. `ScrollView` is built on it and owns the
/// position.
public struct _ScrollModifier: ViewModifier {
    public var axes: Axis.Set
    public var showsIndicators: Bool
    /// How far the content has been scrolled from its beginning.
    public var offset: LayoutPoint
    public var onScroll: (LayoutPoint) -> Void
    /// Whether scrolling is turned off: the content is still clipped, and a scroll goes on to what is around it.
    public var isDisabled = false
    /// The axes whose indicator is drawn, among those that scroll.
    public var indicatorAxes: Axis.Set = [.horizontal, .vertical]

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_ScrollModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, owner: inputs.owner) { child in
            value.value.node(around: child, identity: UInt64(value.id.rawValue))
        }
        return outputs
    }

    private func node(around child: LayoutEngineBox, identity: UInt64) -> LayoutEngineBox {
        let horizontal = axes.contains(.horizontal)
        let vertical = axes.contains(.vertical)
        /// The size of the content in a viewport of `width` by `height`: unbounded along the axes that scroll.
        func content(_ width: Double?, _ height: Double?) -> LayoutSize {
            child.size(ProposedLayoutSize(width: horizontal ? nil : width, height: vertical ? nil : height))
        }
        return LayoutEngineBox(
            priority: child.priority,
            measure: { proposal in
                let size = content(proposal.width, proposal.height)
                func side(_ scrolls: Bool, _ proposed: Double?, _ ideal: Double) -> Double {
                    guard scrolls, let proposed, proposed.isFinite else { return ideal }
                    return proposed
                }
                return LayoutSize(
                    width: side(horizontal, proposal.width, size.width),
                    height: side(vertical, proposal.height, size.height))
            },
            draw: { frame in
                let size = content(frame.width, frame.height)
                let maxX = horizontal ? max(0, size.width - frame.width) : 0
                let maxY = vertical ? max(0, size.height - frame.height) : 0
                let x = min(max(offset.x, 0), maxX)
                let y = min(max(offset.y, 0), maxY)
                let isDisabled = isDisabled
                let region = HitRegion(id: identity, kind: .scroll, scroll: { deltaX, deltaY in
                    guard !isDisabled else { return false }
                    let next = LayoutPoint(x: min(max(x - deltaX, 0), maxX), y: min(max(y - deltaY, 0), maxY))
                    guard next.x != x || next.y != y else { return false }
                    onScroll(next)
                    return true
                })
                let small = displayIdentity(identity)
                func item(_ rect: LayoutRect, _ content: DisplayListContent) -> DisplayListItem {
                    DisplayListItem(
                        frame: rect.origin, size: rect.size, version: DisplayVersion(value: 1), identity: small,
                        payload: 5, content: content)
                }
                // Along an axis that does not scroll, the content is centred.
                let place = LayoutRect(
                    x: horizontal ? frame.origin.x - x : frame.origin.x + (frame.width - size.width) / 2,
                    y: vertical ? frame.origin.y - y : frame.origin.y + (frame.height - size.height) / 2,
                    width: size.width, height: size.height)
                var items = [hitItem(region, frame: frame, identity: small),
                             item(frame, .beginClip(cornerRadius: 0, isEllipse: false))]
                items += child.items(in: place)
                items.append(item(frame, .endEffect))
                if showsIndicators, indicatorAxes.contains(.vertical), maxY > 0 {
                    let length = max(20, frame.height * frame.height / size.height)
                    let top = frame.origin.y + (frame.height - length) * y / maxY
                    items.append(item(
                        LayoutRect(x: frame.origin.x + frame.width - 6, y: top, width: 4, height: length),
                        .capsule(colorRed: 0.5, colorGreen: 0.5, colorBlue: 0.5, colorAlpha: 0.5)))
                }
                if showsIndicators, indicatorAxes.contains(.horizontal), maxX > 0 {
                    let length = max(20, frame.width * frame.width / size.width)
                    let left = frame.origin.x + (frame.width - length) * x / maxX
                    items.append(item(
                        LayoutRect(x: left, y: frame.origin.y + frame.height - 6, width: length, height: 4),
                        .capsule(colorRed: 0.5, colorGreen: 0.5, colorBlue: 0.5, colorAlpha: 0.5)))
                }
                return items
            })
    }
}

/// Keeps a page in the hierarchy, with its state, while only the active one takes room and is drawn. Navigation is
/// built on it.
public struct _PageModifier: ViewModifier {
    public var isActive: Bool

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_PageModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, owner: inputs.owner) { child in
            let isActive = value.value.isActive
            return LayoutEngineBox(
                priority: child.priority,
                measure: { isActive ? child.size($0) : .zero },
                draw: { isActive ? child.items(in: $0) : [] })
        }
        return outputs
    }
}

extension View {
    nonisolated public func _scrollable(
        _ axes: Axis.Set, showsIndicators: Bool, offset: LayoutPoint, isDisabled: Bool = false,
        indicatorAxes: Axis.Set = [.horizontal, .vertical], onScroll: @escaping (LayoutPoint) -> Void
    ) -> ModifiedContent<Self, _ScrollModifier> {
        modifier(_ScrollModifier(axes: axes, showsIndicators: showsIndicators, offset: offset, onScroll: onScroll,
                                 isDisabled: isDisabled, indicatorAxes: indicatorAxes))
    }

    nonisolated public func _page(isActive: Bool) -> ModifiedContent<Self, _PageModifier> {
        modifier(_PageModifier(isActive: isActive))
    }
}

/// Hands the wheel and trackpad scrolling over its view to `handler`, which says whether it used it; what it does not
/// use goes on to the views around it, such as the scroll view that holds this one.
public struct _ScrollWheelModifier: ViewModifier {
    public var handler: (_ deltaX: Double, _ deltaY: Double) -> Bool

    public func body(content: Content) -> some View {
        content
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<_ScrollWheelModifier>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, owner: inputs.owner) { child in
            let handler = value.value.handler
            let identity = UInt64(value.id.rawValue)
            return LayoutEngineBox(
                priority: child.priority,
                measure: { child.size($0) },
                draw: { frame in
                    let region = HitRegion(id: identity, kind: .scroll, scroll: { handler($0, $1) })
                    return [hitItem(region, frame: frame, identity: displayIdentity(identity))] + child.items(in: frame)
                })
        }
        return outputs
    }
}

extension View {
    /// Hands the scrolling over this view to `handler`, which returns whether it used it.
    nonisolated public func _onScrollWheel(
        _ handler: @escaping (_ deltaX: Double, _ deltaY: Double) -> Bool
    ) -> ModifiedContent<Self, _ScrollWheelModifier> {
        modifier(_ScrollWheelModifier(handler: handler))
    }
}
