import AtomicGraph

extension LayoutEngineBox {
    /// This node, drawing between the start and the end of an effect over `area` of its frame.
    func surrounded(
        identity: UInt32,
        hasContinuousCorners: Bool = false,
        cutsPointer: Bool = true,
        by begin: @escaping (_ area: LayoutRect) -> (DisplayListContent, LayoutRect)
    ) -> LayoutEngineBox {
        redrawing { frame in
            let (content, area) = begin(frame)
            func marker(_ content: DisplayListContent) -> DisplayListItem {
                DisplayListItem(
                    frame: area.origin,
                    size: area.size,
                    version: DisplayVersion(value: 1),
                    identity: identity,
                    payload: 5,
                    content: content)
            }
            var opening = marker(content)
            if hasContinuousCorners { opening.hasContinuousCorners = true }
            if !cutsPointer { opening.allowsHitTesting = false }
            return [opening] + self.items(in: frame) + [marker(.endEffect)]
        }
    }
}

extension _ClipEffect {
    nonisolated public static func _makeView(
        modifier: _GraphValue<_ClipEffect<ClipShape>>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        wrapNode(&outputs, in: inputs) { child in
            let clip = value.value
            let shape = clip.shape
            // As in SwiftUI, what is cut out is not seen, but the pointer still finds it.
            return child.surrounded(identity: displayIdentity(value.id),
                                    hasContinuousCorners: shape._hasContinuousCorners, cutsPointer: false) { frame in
                // The shape may not fill the frame, as a circle in a rectangle does not.
                var size = shape.sizeThatFits(ProposedLayoutSize(width: frame.width, height: frame.height))
                if shape is Circle {
                    let side = min(size.width, size.height)
                    size = LayoutSize(width: side, height: side)
                }
                let area = LayoutRect(
                    origin: LayoutPoint(
                        x: frame.origin.x + (frame.width - size.width) / 2,
                        y: frame.origin.y + (frame.height - size.height) / 2),
                    size: size)
                func marker(radius: Double = 0, ellipse: Bool = false, elements: [Path.Segment]? = nil) -> DisplayListContent {
                    .beginClip(cornerRadius: radius, isEllipse: ellipse, elements: elements,
                               isEOFilled: clip.style.isEOFilled, antialiased: clip.style.isAntialiased)
                }
                let content: DisplayListContent
                switch shape.displayListContent {
                case .roundedRect(let radius, _, _, _, _):
                    content = marker(radius: min(radius, min(size.width, size.height) / 2))
                case .capsule:
                    content = marker(radius: min(size.width, size.height) / 2)
                case .ellipse:
                    content = marker(ellipse: true)
                case .fillRect where shape is Rectangle:
                    content = marker()
                default:
                    let local = LayoutRect(x: 0, y: 0, width: area.width, height: area.height)
                    content = marker(elements: shape.path(in: local).elements)
                }
                return (content, area)
            }
        }
        return outputs
    }
}

/// Cuts a view to its frame, also for the pointer, as the views of the platform that hold others do.
public struct _ContainerClipModifier: _RemoveGlobalActorIsolation, ViewModifier {
    public func body(content: Content) -> some View { content }

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>, inputs: _ViewInputs, body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let identity = displayIdentity(modifier.value.id)
        wrapNode(&outputs, in: inputs) { child in
            child.surrounded(identity: identity) { (.beginClip(cornerRadius: 0, isEllipse: false), $0) }
        }
        return outputs
    }
}

nonisolated extension View {
    /// Cuts the view to its frame, where neither the eye nor the pointer finds the rest.
    nonisolated public func _clippedContainer() -> some View { modifier(_ContainerClipModifier()) }
}

extension _ShadowEffect {
    nonisolated public static func _makeView(
        modifier: _GraphValue<_ShadowEffect>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value
        let environment = inputs.base.environment
        wrapNode(&outputs, in: inputs) { child in
            let shadow = value.value
            let color = shadow.color.resolved(in: environment.value)
            let content = DisplayListContent.beginShadow(
                radius: Double(shadow.radius),
                x: Double(shadow.offset.width),
                y: Double(shadow.offset.height),
                red: color.red,
                green: color.green,
                blue: color.blue,
                alpha: color.opacity)
            return child.surrounded(identity: displayIdentity(value.id)) { (content, $0) }
        }
        return outputs
    }
}

nonisolated extension View {
    /// Rounds the corners of this view.
    nonisolated public func cornerRadius(_ radius: Double) -> some View {
        cornerRadius(radius, antialiased: true)
    }

    /// Rounds the corners of this view, optionally smoothing the clipping edges.
    nonisolated public func cornerRadius(_ radius: Double, antialiased: Bool) -> some View {
        clipShape(RoundedRectangle(cornerRadius: radius), style: FillStyle(antialiased: antialiased))
    }
}
